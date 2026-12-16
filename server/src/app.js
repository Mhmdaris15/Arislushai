// The HTTP API. Dependencies are passed in, so tests run without Firebase or a model.
import http from 'node:http';
import { LANGUAGES, summaryRequest, summarySystemPrompt } from './prompt.js';
import { UpstreamError } from './upstream.js';

export const VERSION = '1.0.0';
const MAX_BODY = 512 * 1024;
const MAX_TRANSCRIPT = 100_000;

class HttpError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

/**
 * @param {{store: ReturnType<import('./store.js').openStore>,
 *          verifyToken: (token: string) => Promise<{uid: string, email?: string}>,
 *          generate: (req: {system: string, user: string}) => Promise<string>,
 *          now?: () => Date,
 *          config: {dailyLimit: number, globalDailyLimit: number, adminToken?: string,
 *                   serverSummaries: boolean, notice: string}}} deps
 */
export function createServer({ store, verifyToken, generate, now = () => new Date(), config }) {
  const today = () => now().toISOString().slice(0, 10);

  const user = async (req) => {
    const m = /^Bearer (.+)$/.exec(req.headers.authorization ?? '');
    if (!m) throw new HttpError(401, 'Sign in with Google in Settings to use server summaries.');
    try {
      return await verifyToken(m[1]);
    } catch {
      throw new HttpError(401, 'Your sign-in has expired. Sign in again in Settings.');
    }
  };

  const readJson = (req) =>
    new Promise((resolve, reject) => {
      let size = 0;
      const chunks = [];
      req.on('data', (c) => {
        size += c.length;
        if (size > MAX_BODY) {
          reject(new HttpError(413, 'That transcript is too long for one summary.'));
          req.destroy();
        } else chunks.push(c);
      });
      req.on('end', () => {
        try {
          resolve(JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}'));
        } catch {
          reject(new HttpError(400, 'The request is not valid JSON.'));
        }
      });
      req.on('error', reject);
    });

  const routes = {
    'GET /health': async () => ({ ok: true, version: VERSION }),

    'GET /v1/config': async () => ({ serverSummaries: config.serverSummaries, notice: config.notice }),

    'GET /v1/me': async (req) => {
      const u = await user(req);
      return { email: u.email ?? '', usedToday: store.usedToday(u.uid, today()), dailyLimit: config.dailyLimit };
    },

    'POST /v1/summarize': async (req) => {
      const u = await user(req);
      if (!config.serverSummaries) {
        throw new HttpError(503, config.notice || 'Server summaries are paused. Use your own key in Settings meanwhile.');
      }
      const body = await readJson(req);
      const transcript = typeof body.transcript === 'string' ? body.transcript.trim() : '';
      const previous = typeof body.previous === 'string' ? body.previous : '';
      if (!LANGUAGES.includes(body.language)) throw new HttpError(400, `Language must be one of ${LANGUAGES.join(', ')}.`);
      if (!transcript) throw new HttpError(400, 'Nothing to summarize yet.');
      if (transcript.length > MAX_TRANSCRIPT) throw new HttpError(400, 'That transcript is too long for one summary.');

      const day = today();
      if (store.usedToday(u.uid, day) >= config.dailyLimit) {
        throw new HttpError(429, `You have used your ${config.dailyLimit} summaries a day on the server. Try again tomorrow, or add your own key in Settings.`);
      }
      if (store.totalToday(day) >= config.globalDailyLimit) {
        throw new HttpError(503, 'The server has written all the summaries it can today. Try again tomorrow, or add your own key in Settings.');
      }
      let reply;
      try {
        reply = await generate({ system: summarySystemPrompt(body.language), user: summaryRequest(transcript, previous) });
      } catch (e) {
        if (e instanceof UpstreamError) throw new HttpError(e.status === 503 && !e.transient ? 503 : 502, e.message);
        throw e;
      }
      store.countSummary(u.uid, u.email, day);
      return { reply };
    },

    'POST /v1/feedback': async (req) => {
      const u = await user(req);
      const body = await readJson(req);
      const message = typeof body.message === 'string' ? body.message.trim() : '';
      if (!message) throw new HttpError(400, 'Write something first.');
      store.addFeedback({
        at: now().toISOString(),
        uid: u.uid,
        email: u.email,
        message: message.slice(0, 5000),
        appVersion: typeof body.appVersion === 'string' ? body.appVersion.slice(0, 40) : null,
        device: typeof body.device === 'string' ? body.device.slice(0, 120) : null,
      });
      return { ok: true };
    },

    'GET /v1/admin/stats': async (req) => {
      if (!config.adminToken || req.headers['x-admin-token'] !== config.adminToken) throw new HttpError(401, 'Not allowed.');
      const day = today();
      return {
        day,
        summariesToday: store.totalToday(day),
        peopleToday: store.peopleToday(day),
        feedback: store.recentFeedback(50),
      };
    },
  };

  return http.createServer(async (req, res) => {
    const path = new URL(req.url, 'http://x').pathname;
    const route = routes[`${req.method} ${path}`];
    let status = 200;
    let payload;
    try {
      if (!route) throw new HttpError(404, 'Not found.');
      payload = await route(req);
    } catch (e) {
      status = e instanceof HttpError ? e.status : 500;
      payload = { error: e instanceof HttpError ? e.message : 'Something went wrong on the server.' };
      if (status === 500) console.error(e);
    }
    res.writeHead(status, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' });
    res.end(JSON.stringify(payload));
  });
}
