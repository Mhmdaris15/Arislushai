// Production wiring: Firebase ID tokens, SQLite on a volume, keys from the environment. Keys are never logged.
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { createServer } from './app.js';
import { openStore } from './store.js';
import { makeGenerate } from './upstream.js';

const env = process.env;
if (!env.FIREBASE_PROJECT_ID) {
  console.error('FIREBASE_PROJECT_ID is required.');
  process.exit(1);
}
initializeApp({ projectId: env.FIREBASE_PROJECT_ID });
const auth = getAuth();

const server = createServer({
  store: openStore(env.DB_PATH || '/data/arislushai.db'),
  verifyToken: async (token) => {
    const t = await auth.verifyIdToken(token);
    return { uid: t.uid, email: t.email };
  },
  generate: makeGenerate({
    geminiKey: env.GEMINI_API_KEY,
    geminiModel: env.GEMINI_MODEL,
    nvidiaKey: env.NVIDIA_API_KEY,
    nvidiaModel: env.NVIDIA_MODEL,
    backoffMs: 2000,
  }),
  config: {
    dailyLimit: Number(env.DAILY_LIMIT || 60),
    globalDailyLimit: Number(env.GLOBAL_DAILY_LIMIT || 900),
    adminToken: env.ADMIN_TOKEN,
    serverSummaries: env.SERVER_SUMMARIES !== 'off',
    notice: env.NOTICE || '',
  },
});

const port = Number(env.PORT || 8080);
server.listen(port, () =>
  console.log(
    `Arislushai server on :${port}. Gemini key: ${env.GEMINI_API_KEY ? 'set' : 'missing'}, ` +
      `NVIDIA key: ${env.NVIDIA_API_KEY ? 'set' : 'missing'}.`,
  ),
);
