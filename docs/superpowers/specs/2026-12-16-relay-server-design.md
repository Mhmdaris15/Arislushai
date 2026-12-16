# Relay server, sign-in and telemetry: design

Approved by the owner on 2026-12-16 ("Yes, build it").

## Why

Google blocks the Gemini API from Russia, and NVIDIA may too. Students then need a VPN on the phone that gets past
Google's block, plus a key of their own. With a relay on the owner's VPS (Hostinger, Germany), the server calls
Gemini with the owner's key: students need only a connection that reaches the server, and no key.

The owner also wants production insight: crashes, usage, performance and feedback from every installed copy.

## Goals

- A third summary provider in the app, "Arislushai server": no key, needs Google sign-in.
- Server owns the prompt and the key, so it is not a general-purpose LLM proxy.
- Per-user and global daily limits, so a leaked address cannot burn the owner's quota.
- Firebase Crashlytics, Analytics and Performance in the app; feedback form that posts to the server.
- A small remote switch (`/v1/config`): the owner can turn server summaries off or show a notice without a release.

## Non-goals and anti-goals

- **Sign-in never gates captions.** The app opens and captions offline with no account; sign-in is only for online
  features. A login wall in a lecture hall without internet would be a failure even if it "works".
- No audio goes to the server. Only transcript text, as with the other providers.
- The existing services on the VPS (Coolify, Traefik, n8n, LiteLLM, VPN containers) are not modified.

## Approaches considered

1. **Route through the VPS's LiteLLM.** It has only Qwen via DashScope (costs the owner credits); adding Gemini means
   restarting a stack n8n depends on. Rejected.
2. **Own small Node service behind Coolify's Traefik** (chosen). Docker container with Traefik labels like n8n's,
   Let's Encrypt certificate, `sslip.io` hostname until the owner picks a domain. Verifies Firebase ID tokens with
   `firebase-admin` (needs only the project id), stores usage and feedback in SQLite (`node:sqlite`).
3. **Firebase Cloud Functions.** Needs the Blaze plan and runs on Google's servers, which does not help with the
   location block. Rejected.

## Server API

- `GET /health` → `{ok, version}`
- `GET /v1/config` → `{serverSummaries, notice}` (from env; public)
- `GET /v1/me` (auth) → `{email, usedToday, dailyLimit}`
- `POST /v1/summarize` (auth) `{transcript, previous?, language}` → `{reply}`; the app parses the reply as today.
- `POST /v1/feedback` (auth) `{message, appVersion?, device?}` → `{ok}`
- `GET /v1/admin/stats` (`x-admin-token`) → users, summaries today, recent feedback.

Upstream: Gemini (`GEMINI_API_KEY`, model `GEMINI_MODEL`), falling back to NVIDIA when `NVIDIA_API_KEY` is set and
Gemini is overloaded or rate-limited. Keys live in an env file on the VPS that the owner fills in.

## Left to the builder

Port the summary prompt from the app (duplicated: the server must own it). Limits: transcript ≤ 100 000 characters,
`DAILY_LIMIT` 60 per user, `GLOBAL_DAILY_LIMIT` 900.
