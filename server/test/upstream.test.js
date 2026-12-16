import { test } from 'node:test';
import assert from 'node:assert/strict';
import { makeGenerate, UpstreamError } from '../src/upstream.js';

const json = (body, status = 200) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
const gemini = (text) => json({ candidates: [{ content: { parts: [{ text }] } }] });
const nvidia = (text) => json({ choices: [{ message: { content: text } }] });
const req = { system: 's', user: 'u' };

test('calls Gemini with the key in a header, never in the URL', async () => {
  let seen;
  const generate = makeGenerate({
    geminiKey: 'g-secret',
    geminiModel: 'gemini-3.1-flash-lite',
    fetch: async (url, init) => ((seen = { url, init }), gemini('OK')),
  });
  assert.equal(await generate(req), 'OK');
  assert.doesNotMatch(String(seen.url), /g-secret/);
  assert.match(String(seen.url), /models\/gemini-3.1-flash-lite:generateContent$/);
  assert.equal(seen.init.headers['x-goog-api-key'], 'g-secret');
});

test('falls back to NVIDIA when Gemini is rate-limited, if an NVIDIA key is set', async () => {
  const urls = [];
  const generate = makeGenerate({
    geminiKey: 'g',
    geminiModel: 'm',
    nvidiaKey: 'nvapi-n',
    nvidiaModel: 'qwen/qwen4-35b-a3b',
    retries: 1,
    fetch: async (url) => (urls.push(String(url)), String(url).includes('nvidia') ? nvidia('<think>x</think>from nvidia') : json({ error: { message: 'quota' } }, 429)),
  });
  assert.equal(await generate(req), 'from nvidia');
  assert.equal(urls.filter((u) => u.includes('nvidia')).length, 1);
});

test('a configuration error is reported, not hidden by the fallback', async () => {
  const generate = makeGenerate({
    geminiKey: 'g',
    geminiModel: 'm',
    nvidiaKey: 'n',
    fetch: async () => json({ error: { message: 'API key not valid' } }, 400),
  });
  await assert.rejects(generate(req), (e) => e instanceof UpstreamError && /server's Gemini key/.test(e.message));
});

test('with no keys configured, it says so plainly', async () => {
  const generate = makeGenerate({ fetch: async () => gemini('never') });
  await assert.rejects(generate(req), /not set up yet/);
});
