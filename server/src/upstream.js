// Calls the model that writes summaries: Gemini first, NVIDIA as a fallback when Gemini is overloaded.

export class UpstreamError extends Error {
  /** @param {number} status HTTP status from the provider, 0 for network problems. */
  constructor(message, status = 0) {
    super(message);
    this.status = status;
  }
  get transient() {
    return this.status === 0 || this.status === 429 || this.status >= 500;
  }
}

async function post(fetchFn, url, headers, body, who) {
  let res;
  try {
    res = await fetchFn(url, {
      method: 'POST',
      headers: { 'content-type': 'application/json', ...headers },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(120_000),
    });
  } catch (e) {
    throw new UpstreamError(`${who} could not be reached (${e.name}). Try again.`, 0);
  }
  const text = await res.text();
  let json;
  try {
    json = JSON.parse(text);
  } catch {
    json = {};
  }
  if (!res.ok) {
    const msg = json?.error?.message ?? json?.detail ?? json?.title ?? text.slice(0, 200);
    throw new UpstreamError(explain(who, res.status, String(msg)), res.status);
  }
  return json;
}

function explain(who, status, msg) {
  if (status === 400 && /api key/i.test(msg)) return `The server's ${who} key is not valid. Tell the app's owner.`;
  if (status === 401 || status === 403) return `The server's ${who} key was refused (${status}). Tell the app's owner.`;
  if (status === 429) return `${who} has reached the server's limit for now. Try again in a few minutes.`;
  if (status >= 500) return `${who} is busy right now (${status}). Try again in a minute.`;
  return `${who} refused the request (${status}): ${msg}`;
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/**
 * Returns `generate({system, user}) => Promise<string>`.
 * @param {{geminiKey?: string, geminiModel?: string, nvidiaKey?: string, nvidiaModel?: string,
 *          retries?: number, backoffMs?: number, fetch?: typeof fetch}} o
 */
export function makeGenerate(o) {
  const fetchFn = o.fetch ?? fetch;
  const retries = o.retries ?? 3;
  const backoffMs = o.backoffMs ?? 0;

  const gemini = async ({ system, user }) => {
    const model = (o.geminiModel || 'gemini-3.1-flash-lite').replace(/^models\//, '');
    const j = await post(
      fetchFn,
      `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
      { 'x-goog-api-key': o.geminiKey },
      {
        systemInstruction: { parts: [{ text: system }] },
        contents: [{ role: 'user', parts: [{ text: user }] }],
        generationConfig: { temperature: 0.3, maxOutputTokens: 2048 },
      },
      'Gemini',
    );
    const text = (j.candidates?.[0]?.content?.parts ?? []).map((p) => p.text ?? '').join('');
    if (!text.trim()) throw new UpstreamError('Gemini sent an empty reply. Try again.', 502);
    return text;
  };

  const nvidia = async ({ system, user }) => {
    const j = await post(
      fetchFn,
      'https://integrate.api.nvidia.com/v1/chat/completions',
      { authorization: `Bearer ${o.nvidiaKey}`, accept: 'application/json' },
      {
        model: o.nvidiaModel || 'qwen/qwen4-35b-a3b',
        messages: [
          { role: 'system', content: system },
          { role: 'user', content: user },
        ],
        temperature: 0.3,
        max_tokens: 2048,
        stream: false,
      },
      'NVIDIA',
    );
    const text = String(j.choices?.[0]?.message?.content ?? '').replace(/<think>[\s\S]*?<\/think>/g, '').trim();
    if (!text) throw new UpstreamError('NVIDIA sent an empty reply. Try again.', 502);
    return text;
  };

  const withRetries = async (fn, req) => {
    for (let attempt = 1; ; attempt++) {
      try {
        return await fn(req);
      } catch (e) {
        if (!(e instanceof UpstreamError) || !e.transient || attempt >= retries) throw e;
        await sleep(backoffMs * 2 ** (attempt - 1));
      }
    }
  };

  return async (req) => {
    if (!o.geminiKey && !o.nvidiaKey) {
      throw new UpstreamError('Server summaries are not set up yet: the server has no model key.', 503);
    }
    if (!o.geminiKey) return withRetries(nvidia, req);
    try {
      return await withRetries(gemini, req);
    } catch (e) {
      // Only overload and limits fall back; a wrong key or model must be seen and fixed.
      if (o.nvidiaKey && e instanceof UpstreamError && e.transient) return withRetries(nvidia, req);
      throw e;
    }
  };
}
