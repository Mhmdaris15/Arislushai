# Phase 3: a multi-page app ready for friends

**Owner's request (2026-12-16):** turn the single audio-lab page into a production app friends can use in lectures,
at least as comfortable as the Kotlin app; restore AI summaries with Gemini; add assets so it does not look generic;
CI on GitHub Actions; a public GitHub release. Owner is away: Claude decides and records the calls below.

## Structure

Three tabs in the floating pill nav (PLAN.md planned four; AI setup and the lab move under Settings so nobody lands on
developer tools):

- **Live**: obsidian hero card (timer, level bars, Start/Stop, ✦ Summary), caption stream underneath with the newest
  caption at the bottom, auto-follow, a "↓ Live" pill when scrolled up, tentative caption last. Empty state with a 3D
  illustration. After Stop: a card linking to the saved recording in History.
- **History**: recordings grouped by day (Today / Yesterday / date); card shows the AI title or the first words,
  length and start time, and two preview lines. Session page: summary card (generate / regenerate), full transcript
  with translations, copy all, share as TXT or JSON, copy one caption by long-press, delete.
- **Settings**: translation languages, AI summaries (Gemini key, model picker from the key's own model list, test,
  summary language, auto-summary on stop), recording (models status, re-download), speed test (the old lab),
  about and licenses.

## Storage

Per recording folder `sessions/<yyyyMMdd-HHmmss>/`: `audio.wav` (exists), `captions.jsonl` appended per final caption
and per translation (`{"i":3,"s":…,"l":…,"ru":"…"}` then `{"i":3,"tr":{"en":"…"}}`), so a killed app loses at most the
caption being decoded; `meta.json` written on stop (length, caption count) and after summaries (title, summary).
A folder without `meta.json` is still listed (recovered from `captions.jsonl`).

## AI summaries

Gemini only for now (OpenRouter from the Kotlin app → BACKLOG). Key in `flutter_secure_storage`, sent in the
`x-goog-api-key` header, never logged or in URLs. Default model `gemini-3.1-flash-lite` (free tier, verified in the
Kotlin app); "Choose model" lists the key's models from `v1beta/models`. Prompt, reply format and retry policy (3
tries, 2 s then 4 s, on 429/5xx) ported from the Kotlin app. Only transcript text is sent, only when a key is saved
and the user asks (✦ Summary, Summarize in History) or auto-summary on stop is on.

## Visual identity

Soft-Aura Bento from PLAN.md stays (owner's preference). The one bold element: pastel 3D illustrations from
Microsoft Fluent Emoji 3D (MIT) on empty states, setup and onboarding only — never in the caption stream. Launcher
icon from `docs/assets/logo-512.png`; app label "Арислушай". Copy rules: sentence case, no all-caps labels, no
"A · B" meta strings, monospace only for the timer and numbers.

## Release

GitHub Actions: analyze, test, build APKs on every push and PR touching `flutter_app/`. Release APKs are signed
locally with the 1.0.1 key (the key is never uploaded; CI signing is the owner's call). Version 2.0.0.
