<div align="center">

<img src="docs/assets/logo-512.png" alt="Арислушай logo" width="180" />

# Арислушай

**Offline Russian lecture captions with English and Indonesian translation, on your phone.**

[![Build](https://github.com/Mhmdaris15/Arislushai/actions/workflows/build.yml/badge.svg)](https://github.com/Mhmdaris15/Arislushai/actions/workflows/build.yml)
[![Release](https://img.shields.io/github/v/release/Mhmdaris15/Arislushai?label=release)](https://github.com/Mhmdaris15/Arislushai/releases/latest)
[![License](https://img.shields.io/badge/license-Apache%202.0-blue)](LICENSE)
![Platform](https://img.shields.io/badge/platform-Android%2010%2B%20(arm64)-3DDC84)
![Kotlin](https://img.shields.io/badge/Kotlin-2.4-7F52FF)
![Offline](https://img.shields.io/badge/recognition%20%2B%20translation-offline-1B4332)

</div>

Арислушай ("Aris, listen") helps a student who does not yet follow spoken Russian keep up with lectures and seminars.
It listens through the microphone, shows **Russian captions as they are spoken**, and translates them into **English or
Indonesian**, all on the phone. Audio and transcripts never leave the device unless you opt in to AI summaries.

<div align="center">

| Live | History | AI | Lab |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/live.png" width="190" /> | <img src="docs/screenshots/history.png" width="190" /> | <img src="docs/screenshots/ai.png" width="190" /> | <img src="docs/screenshots/lab.png" width="190" /> |

</div>

## Features

- **Live captions, offline.** Russian speech recognition with [GigaAM v3](https://github.com/salute-developers/GigaAM) running on-device through [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx).
- **English and Indonesian translation** on-device with Google ML Kit (Russian to Indonesian pivots through English).
- **Tentative captions.** Dimmed italic text and translation appear for speech still in progress and are replaced by the final caption when the chunk ends.
- **Endless feed.** Scroll back through the whole lecture while it keeps recording; a **↓ Live** button jumps back.
- **History.** Every recording is saved as it happens (a crash loses nothing), shown as an expandable section with its own title and summary. Deleting a recording removes its audio, transcript and summary.
- **Optional AI summaries and titles.** Sign in with Google and use the Arislushai server (2.1), or enter your own free Gemini or NVIDIA key (1.0.1 takes Gemini or OpenRouter). The server calls Gemini for you, so from Russia any VPN that reaches it is enough. Press **✦ Summary** at any time, or let the app summarise when a recording ends. Off until you choose a provider.
- **Send feedback** from Settings, and optionally share crash reports and usage (on by default, one switch in Settings; never audio or transcripts).
- **Works with the screen locked.** A foreground microphone service plus captions shown over the lock screen keep the app running at full speed.
- **Built-in benchmarks.** Replay a WAV file and get a report of speed, delay, memory, battery and heat.

## How it works

```mermaid
flowchart LR
    Mic["Microphone<br/>16 kHz mono"] --> Disk[("audio.wav<br/>saved first")]
    Mic --> VAD["Silero VAD v5"]
    VAD --> Chunk["Chunker<br/>≤ 6 s, padded,<br/>cut at quiet moments"]
    Chunk --> ASR["GigaAM v3<br/>sherpa-onnx"]
    ASR --> MT["ML Kit<br/>RU → EN / ID"]
    MT --> UI["Live feed"]
    ASR --> Hist[("results.jsonl<br/>per recording")]
    Hist -. "opt-in, text only" .-> LLM["Arislushai server, Gemini<br/>or NVIDIA: summary + title"]
```

Audio is written to disk before any recognition, so a slow phone creates a visible queue instead of lost audio.

## Measured results

Measured on one **Samsung Galaxy A54 (SM-A546E, Exynos 1380, 7.6 GB RAM, Android 16)** by replaying a single 99-second
Russian lecture recording in real time with the screen locked. This is a small sample, not a benchmark suite.

| Measure | Result |
|---|---|
| Speech decode, per chunk (median / worst) | 0.67 s / 1.0 s for chunks of up to 5.8 s |
| Decode speed vs. audio (speech only) | 0.17× real time |
| Translation, per language per chunk | about 0.2 to 0.5 s |
| Wait until a chunk's first word is shown (median / p95 / worst) | 6.8 s / 7.7 s / 7.8 s |
| Queue depth | never above 2; did not grow |
| Memory | about 450 to 550 MB resident |
| Model load, warm | about 1.9 s |

**Not yet measured:** a 45 to 60 minute sustained run (battery, heat, memory growth), recognition accuracy against a human
transcript, and translation quality beyond spot checks. See [Known limitations](#known-limitations).

Two findings shaped the design:

- **Screen locked means slow.** With the screen locked and no visible activity, Android put the app in a restricted CPU group
  and decoding ran 5 to 8 times slower. Showing the captions over the lock screen keeps it at full speed.
- **Delay is chunk length, not compute.** The VAD alone produced 14 to 18 second chunks, and a caption cannot appear before
  its chunk ends. The app now cuts chunks itself after about 6 seconds.

The model comparison behind the default choice is in [MODELS.md](MODELS.md).

## Install

### Арислушай 2.0 (recommended, no PC needed)

1. From the [latest release](https://github.com/Mhmdaris15/Arislushai/releases/latest), download
   **`arislushai-2.0.0-arm64.apk`** (about 65 MB; fits almost every phone from the last eight years). If Android says
   the app is not compatible, use `arislushai-2.0.0-armeabi-v7a.apk` (older 32-bit phones) or the universal APK
   (180 MB, works everywhere).
2. Allow installing from your browser or file manager, install it, and open it.
3. It downloads its speech models by itself (**232 MB, once**: about a minute on good Wi-Fi). On mobile data it asks
   first. If you stop it or lose the connection, it continues where it stopped next time.
4. It also downloads the English translation pack (about 30 MB). After that it works in airplane mode.

> **In Russia:** the models come from Hugging Face, which is often blocked or slow there. If the download keeps
> failing, turn on a VPN, tap **Retry**, and turn the VPN off once setup has finished. The app does not need the
> internet after that.

2.0 is a separate app from 1.0.1, so both can stay installed while you switch over. If you used a 2.0 preview,
install 2.0 over it: your recordings stay, and History offers **Transcribe** for the ones the preview saved as
audio only.

**Optional: AI summaries.** The simplest way: open **Settings → AI summaries**, choose **Arislushai server** and
tap **Sign in with Google**. Each account gets 60 summaries a day. From Russia, turn on a VPN while summarising.

Or use your own key: create a free API key in [Google AI Studio](https://aistudio.google.com/apikey), then in
the app open **Settings → AI summaries**, choose Gemini, paste it and tap **Save key**. The default model,
`gemini-3.1-flash-lite`, is on the free tier. A Gemini app subscription (such as Gemini Pro) does not apply to API
keys: Pro models through the API need billing turned on in the key's Google Cloud project.

### Арислушай 1.0.1 (the earlier Kotlin app)

Download `arislushai-1.0.1.apk` from the [1.0.1 release](https://github.com/Mhmdaris15/Arislushai/releases/tag/v1.0.1).
It cannot download its own models; install them from a PC (below).

### Install the models for 1.0.1 (about 220 MB, once)

On a Windows PC with the phone connected over USB (USB debugging on):

```powershell
git clone git@github.com:Mhmdaris15/Arislushai.git
cd Arislushai
.\scripts\push-models.ps1                        # GigaAM v3 transducer + VAD
.\scripts\push-models.ps1 -Models giga-v3-ctc    # or another model
```

The first time you record with English or Indonesian translation turned on, the phone needs internet for a moment to
download the ML Kit translation models (about 30 MB per language). After that everything works in airplane mode.

## Build from source

Requirements: Android Studio (for its bundled JDK 21 and SDK manager), Android SDK platform 37 and build-tools 36, a phone with USB debugging.

```powershell
.\scripts\fetch-deps.ps1                       # downloads the sherpa-onnx library and verifies its SHA-256
$env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'
.\gradlew.bat :app:testDebugUnitTest :app:assembleDebug
adb install -r app\build\outputs\apk\debug\app-debug.apk
```

A signed release APK needs your own keystore: see the comments at the top of [`app/build.gradle.kts`](app/build.gradle.kts).
Without one, `assembleRelease` produces an unsigned APK.

## Using it

1. **Live** tab: tap **Start recording** and allow the microphone and notifications. Pick English, Indonesian, both or
   neither under **Translate into**.
2. Captions appear under the recorder, newest at the bottom. Scroll up to re-read; tap **↓ Live** to jump back.
   Long-press a caption to copy it. **Pause** stops listening without ending the recording.
3. **✦ Summary** (once you are signed in or a key is saved) writes a running summary of what has been said so far.
4. **Stop.** The recording is saved to History; with summaries set up and automatic summaries on, it also gets a title and a
   summary.
5. **History** tab: recordings grouped by day. Open one to read it back, summarise it, **Copy all**, share it as text or
   JSON, or delete it. A recording kept as audio only can be **transcribed** later, on the phone.
6. **Settings**: translation languages, AI summaries, light or dark look, **Speed test** (replays a saved recording
   to measure how fast this phone recognises speech), **Send feedback**, and crash reports and usage sharing.

## Privacy

- Audio is recorded and recognised on the phone and stays in the app's private storage.
- Translation is on-device after the one-time model download.
- AI summaries are **opt-in**. Nothing is sent until you choose a provider. When you press ✦ Summary, or a recording ends with auto-summary on, the **transcript text only** (never audio) is sent to the provider you chose. Your own key is encrypted with an Android Keystore key and sent only in a request header.
- With the **Arislushai server**, the transcript text passes through the app owner's server in Germany, which forwards it to Gemini and does not store it. The server keeps your Google account ID, email and a daily count of your summaries, to enforce the limit. Feedback you send is stored with your email, app version and Android version.
- **Crash reports and usage** (Firebase Crashlytics, Analytics and Performance) are on by default and can be turned off in Settings. They contain app errors, app opens and sessions, and timings such as startup and network request durations, never audio, transcripts or summaries.
- Only record where recording is permitted.

## Project layout

```
app/                       Android app (Kotlin, Jetpack Compose)
  src/main/kotlin/app/arislushai/
    Pipeline.kt            VAD → chunker → recognizer → translation, tentative captions
    LiveService.kt         microphone foreground service, wake lock, end-of-recording summary
    BenchService.kt        file benchmark in a foreground service
    Models.kt, Translation.kt, Wav.kt
    History.kt, Reporting.kt, FileBenchmark.kt
    Llm.kt, AiScreen.kt    optional summaries (Gemini / OpenRouter), key storage
    Screens.kt, Glass.kt, MainActivity.kt   glassmorphism UI
  src/test/                unit tests (summary parser)
scripts/                   fetch-deps.ps1, push-models.ps1
docs/                      PRODUCT_BRIEF.md (original requirements), assets
MODELS.md                  models, licenses, comparison
CHANGELOG.md
```

The original product brief and milestone plan are kept in [`docs/PRODUCT_BRIEF.md`](docs/PRODUCT_BRIEF.md).

## Known limitations

- Android (arm64) only. iOS is under evaluation with Flutter; building for iPhone also needs a Mac.
- 1.0.1: speech models are installed from a PC. The 2.0 preview downloads them itself.
- 2.0 preview: with the screen off, recognition is about 8× slower (a median of 2.7 s per 5 s chunk on a Galaxy A54,
  against 0.3 s with the screen on). It still keeps up: captions arrive a few seconds late and nothing is lost.
- Recognition makes mistakes on rare words, and ML Kit translates slang literally (for example «блин» became "pancake").
- Cutting a long sentence every 6 seconds can split it, which hurts translation of the pieces.
- **AI summaries:** the owner confirmed on a real phone that `gemini-3.1-flash-lite` summarises a live transcript (the default since 1.0.1), both with their own key and through the Arislushai server (2.1). NVIDIA has not been confirmed on a phone yet. Summary quality has not been rated, and OpenRouter has not been tried. Larger Gemini models returned `503 high demand` during testing. Requests are retried up to 3 times on 429 and 5xx errors. Model names go stale: `gemini-2.5-flash` already answers 404 for new keys. Use **Browse available models** and **Test connection** if a default stops working.
- Pressing Back on a tab other than Live closes the app.

## Roadmap

- Measure a sustained 45 to 60 minute lecture (battery, heat, memory) and accuracy against a human transcript.
- Streaming preview model (a small streaming Vosk model reaches first text in about 0.7 s) combined with GigaAM for final text.
- In-app model download with progress; Room database; transcript export (TXT and JSON); recovery of interrupted recordings.
- iPhone and Windows through Flutter (the sherpa-onnx and ML Kit plugins both support iOS).

## Acknowledgements

[sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) (Apache-2.0), [GigaAM](https://github.com/salute-developers/GigaAM) (MIT), [Silero VAD](https://github.com/snakers4/silero-vad) (MIT), [Google ML Kit](https://developers.google.com/ml-kit), Jetpack Compose.

## License

Licensed under the [Apache License 2.0](LICENSE). Copyright 2026 Muhammad Aris Septanugroho. See [NOTICE](NOTICE).
Third-party components and the speech models keep their own licenses (see [MODELS.md](MODELS.md)).
