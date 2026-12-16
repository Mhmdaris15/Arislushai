// Usage counts and feedback in one SQLite file (node:sqlite, built into Node 22.13+).
import { DatabaseSync } from 'node:sqlite';

export function openStore(path) {
  const db = new DatabaseSync(path);
  db.exec(`
    PRAGMA journal_mode = WAL;
    CREATE TABLE IF NOT EXISTS usage (
      uid TEXT NOT NULL, day TEXT NOT NULL, email TEXT, count INTEGER NOT NULL DEFAULT 0,
      PRIMARY KEY (uid, day)
    );
    CREATE TABLE IF NOT EXISTS feedback (
      id INTEGER PRIMARY KEY AUTOINCREMENT, at TEXT NOT NULL, uid TEXT, email TEXT,
      message TEXT NOT NULL, app_version TEXT, device TEXT
    );
  `);
  const get = db.prepare('SELECT count FROM usage WHERE uid = ? AND day = ?');
  const total = db.prepare('SELECT COALESCE(SUM(count), 0) AS n, COUNT(*) AS people FROM usage WHERE day = ? AND count > 0');
  const bump = db.prepare(`INSERT INTO usage (uid, day, email, count) VALUES (?, ?, ?, 1)
    ON CONFLICT (uid, day) DO UPDATE SET count = count + 1, email = excluded.email`);
  const addFeedback = db.prepare(
    'INSERT INTO feedback (at, uid, email, message, app_version, device) VALUES (?, ?, ?, ?, ?, ?)',
  );
  const recentFeedback = db.prepare(
    'SELECT at, email, message, app_version AS appVersion, device FROM feedback ORDER BY id DESC LIMIT ?',
  );
  return {
    usedToday: (uid, day) => get.get(uid, day)?.count ?? 0,
    totalToday: (day) => total.get(day).n,
    peopleToday: (day) => total.get(day).people,
    countSummary: (uid, email, day) => bump.run(uid, day, email ?? null),
    addFeedback: (f) => addFeedback.run(f.at, f.uid, f.email ?? null, f.message, f.appVersion ?? null, f.device ?? null),
    recentFeedback: (limit = 50) => recentFeedback.all(limit).map((r) => ({ ...r })),
  };
}
