# Backlog

Ideas, user requests and open findings that are not yet in a phase of [PLAN.md](PLAN.md).
Read this before every release. Move an item into PLAN.md when it gets scheduled, and delete it here when done.

Last updated: 2026-12-16.

## Now: finish Phase 1

- [ ] **Find out how often the VAD worker runs slow.** In the locked-screen test (2026-12-15, Galaxy A54, 82 s locked)
      the slowest step took 117.6 ms. Nothing was lost and the worker caught up. The audio lab only shows the single
      worst step, so it is unknown whether this was a one-off or happened throughout. Suspected cause: with the
      screen off, background work runs on the slower CPU cores (not confirmed). Measure how many steps are slow,
      whether they cluster while locked, and how long each buffer from the recorder really is.
- [x] **Phone calls no longer stop recording.** With "pause on interruption", a WhatsApp call paused recording
      at the first ring and nothing resumed it. Recording now never pauses for other apps, like the Kotlin app
      (decided 2026-12-15).
- [x] **What is recorded during a call: pure silence.** WhatsApp call test (2026-12-15, Galaxy A54, phone locked
      mid-call): the WAV holds exact zeros for the whole call (16.8–52.5 s, call 17.0–52.2 s), then speech again.
      Nothing private is recorded and timestamps stay aligned with real time.
- [ ] Repeat the call test with an ordinary phone call (not WhatsApp), and on the Oppo phone.
- [x] Commit the Phase 1 work on `feat/phase-1-audio` (merged, PR #1).
- [ ] **Recognition is about 8× slower with the screen off.** Release build, Galaxy A54, 90 s lecture replayed in
      real time (2026-12-15): screen on, decode median 0.32 s per chunk, worst 1.02 s, done 0.3 s after the audio;
      screen off, median 2.72 s, worst 5.69 s, done 5.7 s after the audio. It keeps up, so nothing is lost, but a
      longer, denser lecture might not. Both apps hold a partial wake lock; it does not keep the fast CPU cores.
      Try next: `Process.setThreadPriority` on the recognition thread, `PerformanceHintManager`, fewer threads (4
      may land on the slow cores), and compare with the Kotlin app's numbers screen-off.

## Before the next release

- [x] **Copy transcript text.** Requested by a current user. Done in 2.0: long-press copies one caption (Live and
      History), and a recording's page has Copy all and Share as text or JSON.
      Users are still on the Kotlin app (1.0.1), so a small Kotlin 1.0.2 with the same feature could ship long
      before the Flutter app.
- [ ] **Fix the problem on a friend's Oppo phone.** The app works on Samsung and Realme, but a friend's modern Oppo
      had a problem. Not a processor problem: Flutter and sherpa-onnx support ARM64, 32-bit ARM and x86_64, which
      covers modern phones. Still to find out: what exactly failed (installing, opening, or recording stopping in
      the background), plus the phone model and Android version. Oppo's ColorOS is known for stopping background
      apps aggressively, so check the locked-screen recording there. Realme UI is built on ColorOS too, so a
      difference between the two phones points to the phone's settings or version rather than the brand.
- [x] **Keep the download small.** 2.0 releases ship per-processor APKs (`--split-per-abi`, arm64 65 MB) plus a
      universal one (175 MB). An App Bundle is for later, if the app goes to Google Play.
- [ ] **R8 shrinking is off** in the Flutter release build: it removed constructors ML Kit creates by reflection,
      and translation failed in release only. Turning it back on needs keep rules for `com.google.mlkit` and
      a release-build test of translation. Saves only a few MB.
- [ ] Dark mode: check the text contrast on the dark hero card.
- [ ] **OpenRouter in 2.0.** 1.0.1 takes a Gemini or an OpenRouter key; 2.0 takes Gemini only for now (free tier,
      one provider to test). Add OpenRouter if a user asks for it.
- [ ] **Summary quality.** Rate summaries of a few real lectures per model (Flash-Lite vs Flash vs Pro on a billed
      key) before changing the default model.
- [ ] **Golden tests on CI.** Pixel tests are rendered on Windows and skipped on Linux CI. A Windows CI job, or
      goldens rendered in CI, would catch visual regressions there too.

## Research

- [ ] **Better offline Russian speech models.** GigaAM v3 is the current best in [MODELS.md](MODELS.md), but that
      comparison measured agreement between models, not accuracy. First write a correct transcript of a few minutes
      of a real lecture by hand, then compare candidates against it (accuracy, speed on the A54, size, license).
      Hugging Face is the main source; the owner can connect it, and Perplexity, for this research.
- [ ] **Optional online transcription** (owner request, 2026-12-16: online models are more accurate).
      **Needs a decision first:** PLAN.md promises that audio never leaves the phone. An online option would have to
      be off by default, clearly labelled, and use the user's own key (or the owner's relay server, below). Design it
      as a second speech recognition provider behind the same interface as the on-device one, so the rest of the app
      does not change. Candidates found so far:
      - Google `gemini-3.5-transcribe-live` (Live API, streaming, interim and final results) and the newer Gemini
        Transcribe Live 1 (announced 10 December 2026). Russian support and the `ru-RU` code are not confirmed yet.
        Same location block as Gemini summaries, so from Russia it needs a VPN on the phone or the relay.
        https://ai.google.dev/gemini-api/docs/live-api/live-transcribe
      - NVIDIA `parakeet-1.1b-rnnt-multilingual-asr` on build.nvidia.com: open model, its page lists Russian, same
        NVIDIA key as summaries. https://build.nvidia.com/nvidia/parakeet-1_1b-rnnt-multilingual-asr
      - ElevenLabs, or a self-hosted open-source model on the owner's server.
      Compare against a hand-made transcript of a real lecture: accuracy, delay, price, data retention.

## Owner's server and production tooling (owner request, 2026-12-16)

- [x] **Relay server on the owner's VPS (Hostinger, Germany).** Done in 2.1: `server/`, Google sign-in, 60
      summaries per account a day, 900 for everyone, a privacy note in the README. First request: Phones send transcript text to the owner's server,
      which calls Gemini (or NVIDIA) with a key stored on the server. Students then need any VPN that reaches the
      server, not one that gets past Google's block, and no key of their own. Open questions: who may use it (sign-in,
      quotas, abuse), what it costs the owner, and that lecture transcripts now pass through the owner's server
      (needs a privacy note in the app).
- [x] **Sign-in, crash reports, analytics and in-app feedback** Done in 2.1: sign-in gates only the server option,
      sharing is on by default with a switch in Settings, feedback goes to the owner's server. Still open: whether
      Firebase is reachable from Russia without a VPN (the app keeps working if it is not). First request: (Firebase: Auth, Crashlytics, Analytics,
      Performance). Open questions: whether sign-in gates the whole app or only online features (captions work
      offline today), whether Firebase is reachable from Russia without a VPN, and consent for analytics.
