# Phase 2 design: self-installing models, recognition, translation

Date: 2026-12-15. Approved in conversation by the owner, who then handed over the remaining calls for an
overnight build ("continue the development … till success"). Calls made by Claude are marked *(Claude's call)*.

## Why

Friends of the owner, mostly students in Russia, need live lecture captions. Today the speech models can only be
pushed from the owner's laptop with `adb`. Success: a friend installs one APK, opens it, the app downloads what it
needs by itself, and then shows Russian captions with English and Indonesian translations, offline.

## Goals

1. **First-run setup, automatic.** On first launch the app downloads the required models with progress, resumes
   after a dropped connection, verifies every file, and then opens normally. No laptop, no `adb`.
2. **Recognition.** GigaAM v3 (transducer) turns each VAD chunk into Russian text in a background isolate, with
   dimmed tentative captions while speech is in progress (port of the Kotlin app's behaviour).
3. **Translation.** ML Kit, Russian → English and Russian → Indonesian (ML Kit pivots through English itself).
4. **Installable release APK**, signed with the owner's existing release key, so updates install over each other.

## Non-goals

- The polished Live and History screens (Phase 3). Captions appear in the audio lab for now.
- Copy-transcript button (Phase 3, in BACKLOG.md), online transcription, choosing between models in the UI, iOS.

## Anti-goals

- Copying the models to the project's GitHub releases or bundling them in the APK (owner's decision).
- Anything that can lose recorded audio. Disk-first capture from Phase 1 stays untouched.
- A setup that silently uses ~250 MB of mobile data.

## Decisions

### Where models come from (owner's decision)

Straight from the original sources, pinned to fixed revisions, checked with SHA-256:

| Pack | File | Bytes | SHA-256 | Source |
|---|---|---|---|---|
| `vad` | `silero_vad_v5.onnx` | 2,313,101 | `6b99cbfd…274396` | sherpa-onnx GitHub release `asr-models` (the file the app already uses) |
| `giga-v3-transducer` | `encoder.int8.onnx` | 224,570,814 | `0ec54e5f…9b50` | Hugging Face `csukuangfj/sherpa-onnx-nemo-transducer-giga-am-v3-russian-2025-12-16` @ `0424d626…` |
| | `decoder.onnx` | 3,331,651 | `5d1cfef1…5254` | same |
| | `joiner.onnx` | 1,440,448 | `fd1d02f4…ddd8` | same |
| | `tokens.txt` | 196 | `17cc5144…92f2` | same |
| | `LICENSE` | 1,070 | `f00de671…75aa` | same (MIT, ships with the model) |

Full hashes live in the code's model catalog. If the download fails, the app says so and suggests a VPN
(the owner accepts that for friends in Russia).

### Setup behaviour *(Claude's call, from the owner's "start downloading automatically")*

- Shown at startup when a required pack is missing. Starts by itself on Wi-Fi. On mobile data it asks once
  ("about 230 MB over mobile data?").
- Shows per-pack progress, megabytes and speed. Asks the user to keep the app open; a closed app resumes where it
  stopped on the next launch.
- Files download to `<name>.part` and resume with HTTP Range. A finished file is size- and SHA-256-checked, then
  renamed into place. A pack gets a `.complete` marker with its revision, so later launches do not re-hash 225 MB.
- Models live where `push-models.ps1` puts them (`<external files>/models/<pack>/`), so pushed models keep working;
  existing files without a marker are verified once.
- Failures retry three times with back-off, then show the error with Retry and the VPN tip.

### Recognition *(Claude's call)*

- An `AsrEngine` interface (`transcribe(Float32List) → String`), so an online engine can be added later.
- `GigaAmEngine`: sherpa-onnx offline recognizer, `nemo_transducer`, greedy search, 4 threads (as Kotlin).
- Runs in its own long-lived isolate (`AsrWorker`), separate from the VAD worker, so a 0.7 s decode never delays
  the VAD, which must keep up in real time.
- Finished chunks queue in order. While nothing is queued, the latest in-progress audio (at most once per second,
  at most the last 12 s) gets a tentative decode; a finished chunk always goes first (Kotlin behaviour).
- Reports decode time per chunk, queue depth and caption delay, shown in the audio lab.

### Translation *(Claude's call)*

- `google_mlkit_translation` on the main isolate (the work happens natively, off the UI thread). Finished captions
  are translated.
- **Each translation language can be switched on or off (owner's request, 2026-12-15).** The Kotlin app always
  translated into both. Options: English, Indonesian, both, or none (Russian only). The choice is saved on the phone
  and applies to the next caption. A switched-off language is not translated and its ML Kit pack (about 30 MB) is not
  downloaded; switching it on downloads the pack then. Default for a new install: English on, Indonesian off
  *(Claude's call: the owner's example; setup downloads only what is on)*.

### Release *(Claude's call)*

- Signing read from `~/.arislushai/keystore.properties`, as the Kotlin app does; never committed.
- `flutter build apk --release --split-per-abi` (an ARM64 APK for modern phones) plus one universal APK.
- Left as a **draft** GitHub release for the owner to publish.

## Testing

- Unit tests: downloader against a local HTTP server (resume, checksum mismatch, retries, markers); ASR worker
  ordering and tentative-caption priority with a fake engine.
- On the phone: real first-run download; a WAV replay of a recorded lecture through VAD + ASR to measure decode
  speed in a release-like (profile) build, since debug builds make Dart code slow.

## Approaches considered

- **Model source:** Hugging Face directly (chosen by the owner), a copy on GitHub releases (rejected by the owner),
  inside the APK (rejected: about 300 MB per update).
- **ASR placement:** one worker for VAD and ASR (simpler, but a 0.7 s decode would stall the VAD), or a separate ASR
  worker (chosen).
