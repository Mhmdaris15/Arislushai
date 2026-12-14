# Backlog

Ideas, user requests and open findings that are not yet in a phase of [PLAN.md](PLAN.md).
Read this before every release. Move an item into PLAN.md when it gets scheduled, and delete it here when done.

Last updated: 2026-12-15.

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
- [ ] Commit the Phase 1 work on `feat/phase-1-audio`.

## Before the next release

- [ ] **Copy transcript text.** Requested by a current user: there is no way to copy the transcription today.
      In the Flutter app: copy one caption (long-press) and copy a whole recording (Live and History).
      Users are still on the Kotlin app (1.0.1), so a small Kotlin 1.0.2 with the same feature could ship long
      before the Flutter app.
- [ ] **Fix the problem on a friend's Oppo phone.** The app works on Samsung and Realme, but a friend's modern Oppo
      had a problem. Not a processor problem: Flutter and sherpa-onnx support ARM64, 32-bit ARM and x86_64, which
      covers modern phones. Still to find out: what exactly failed (installing, opening, or recording stopping in
      the background), plus the phone model and Android version. Oppo's ColorOS is known for stopping background
      apps aggressively, so check the locked-screen recording there. Realme UI is built on ColorOS too, so a
      difference between the two phones points to the phone's settings or version rather than the brand.
- [ ] **Keep the download small.** The speech libraries add 15–25 MB per processor type. Publish an App Bundle
      on Google Play, or build separate APKs with `flutter build apk --split-per-abi` for direct sharing.
- [ ] Dark mode: check the text contrast on the dark hero card.

## Research

- [ ] **Better offline Russian speech models.** GigaAM v3 is the current best in [MODELS.md](MODELS.md), but that
      comparison measured agreement between models, not accuracy. First write a correct transcript of a few minutes
      of a real lecture by hand, then compare candidates against it (accuracy, speed on the A54, size, license).
      Hugging Face is the main source; the owner can connect it, and Perplexity, for this research.
- [ ] **Optional online transcription** (for example ElevenLabs, or a self-hosted open-source server).
      **Needs a decision first:** PLAN.md promises that audio never leaves the phone. An online option would have to
      be off by default, clearly labelled, and use the user's own key, like the AI summaries. Design it as a second
      speech recognition provider behind the same interface as the on-device one, so the rest of the app does not
      change. Compare reliability, price, Russian accuracy and the provider's data-retention policy.
