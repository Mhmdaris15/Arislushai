# PLAN.md — Арислушай ("Aris, listen") Flutter Cross-Platform Refactor & UI Overhaul

## 1. Mission & Product Context
Refactor **Арислушай**—an offline, low-latency Russian lecture live transcription and translation app—from native Android (Kotlin + Jetpack Compose) into a single cross-platform **Flutter** codebase targeting **iOS and Android**.

### Core Pipeline Invariants (Do Not Degrade)
Every architectural decision must preserve the reliability and latency characteristics of the v1 Kotlin implementation:
1. **Disk-First Audio Capture:** Record `16 kHz mono PCM` and write `audio.wav` to local storage *before* inference so CPU spikes create a visible queue rather than dropped audio.
2. **Bounded Chunking:** Pass audio through **Silero VAD v5** and enforce a hard chunk cap of **≤ 6 seconds** (padded, split at quiet moments) so live captions appear quickly rather than waiting for 15+ second speech pauses.
3. **100% Offline Inference:**
   - **ASR:** **GigaAM v3** (`transducer` default, `ctc` optional) via `sherpa_onnx` FFI.
   - **Translation:** On-device **Google ML Kit** (`RU → EN` direct; `RU → ID` pivoted via English).
   - **Tentative Captions:** Stream dimmed italic tentative hypotheses during active speech chunks and swap smoothly to finalized text + translation once decoded.
4. **Lock-Screen Execution Parity:** Speech recognition must run at full speed when the phone screen is locked (Android Foreground Service + WakeLock; iOS `AVAudioSession` background audio + Live Activity / lock-screen updates).
5. **Privacy-First Opt-In AI:** Audio never leaves the device. Optional lecture summaries and titles (Gemini / OpenRouter) send **transcript text only** when explicitly triggered or configured with the user's own API key.

---

## 2. Design System (`DESIGN.md` Specification)
Do **not** use stock Material 3 (`AppBar`, `BottomNavigationBar`, `ElevatedButton`, default elevation shadows). Implement a **Soft-Aura + High-Contrast Bento** design system inspired by `docs/design-reference.png`.

### Taste & Motion Dials
- **Design Variance:** `6 / 10` (Asymmetric Bento grids, mixed font weights in hero titles, floating pill navigation, generous whitespace).
- **Motion Intensity:** `5 / 10` (Snappy, tactile micro-interactions; zero decorative scroll-jacking or heavy shaders that compete with ASR CPU threads).
- **Visual Density:** `4 / 10` (Spacious cards with `20px` internal padding and clear hierarchy for fast lecture scanning).

### Color Tokens (`AppColors` ThemeExtension)
- **Canvas Base:** `#F7F7F9`
- **Soft Aura Mesh Blobs (blurred behind translucent surfaces):**
  - Lavender Mist: `#E6DEFA`
  - Warm Peach: `#FDE6D8`
  - Soft Mint Cream: `#EDF5E8`
- **Primary Card Surface:** `#FFFFFF` (and `rgba(255, 255, 255, 0.82)` with `BackdropFilter` blur `sigmaX: 18, sigmaY: 18` over aura gradients)
- **Obsidian Hero Surface & Primary Ink:** `#141416` (used for the active Live Recording Hero Card, primary CTAs, and floating bottom navigation capsule)
- **Secondary Ink / Muted Text:** `#6E6E77`
- **Tentative Caption Ink:** `#8E8E98` (italicized)
- **Accent Highlight Pill:** `#F4F3B8` (soft butter yellow—used for active language/model filter pills, primary action badge inside dark cards, and live status indicators)
- **Semantic Status:** Recording Pulse `#FF4D4D`, Offline Ready `#22C55E`

### Typography (`Plus Jakarta Sans` + `JetBrains Mono`)
- Ensure full **Cyrillic + Latin** glyph support across all weights.
- **Hero Screen Titles:** Mixed-weight contrast—line 1 in `FontWeight.w300` (`28sp`, letter-spacing `-0.4`), line 2 in `FontWeight.w700` (`28sp`, letter-spacing `-0.6`).
- **Live Russian Captions (Primary):** `Plus Jakarta Sans`, `18sp`, `FontWeight.w600`, `height: 1.38` (optimized for rapid scanning during lectures).
- **Live Translation (EN / ID):** `Plus Jakarta Sans`, `15sp`, `FontWeight.w400`, `height: 1.42`, color `#52525B`.
- **Metrics, Timers & Latency Readouts:** `JetBrains Mono` with `FontFeature.tabularFigures()` so changing numbers never cause horizontal layout jitter.

### Spatial & Component Rules
- **Grid:** Strict `8pt` spacing system (`8, 16, 24, 32`).
- **Radii:** Bento cards `28px`, inner nested cards `20px`, filter chips & buttons `999px` (full stadium pill), floating bottom nav `999px`.
- **Icons:** `phosphoricons_flutter` (use `regular` weight for inactive states and `fill` weight inside `#FFFFFF` circular badges for active states).

---

## 3. Target Architecture

```text
lib/
├── main.dart
├── app.dart
├── core/
│   ├── theme/
│   │   ├── app_theme.dart          # ThemeData + AppColors + AppTypography ThemeExtensions
│   │   ├── aura_scaffold.dart      # Reusable pastel mesh gradient background + SafeArea
│   │   ├── bento_card.dart         # Standard & glassmorphic Bento containers
│   │   └── floating_nav_bar.dart   # Floating #141416 capsule nav (Live, History, AI, Lab)
│   ├── audio/
│   │   ├── audio_recorder_service.dart   # 16 kHz mono PCM stream + immediate WAV disk writer
│   │   ├── vad_chunker.dart              # Silero VAD v5 + ≤6s forced split logic
│   │   └── background_session.dart       # Android foreground service + iOS AVAudioSession
│   ├── inference/
│   │   ├── asr_isolate_worker.dart       # Dedicated Dart Isolate for sherpa_onnx GigaAM v3
│   │   ├── translation_service.dart      # ML Kit RU→EN and RU→ID pivot translator
│   │   └── model_manager.dart            # In-app model downloader + SHA-256 verifier
│   └── storage/
│       ├── recording_repository.dart     # results.jsonl + audio.wav session management
│       └── secure_key_store.dart         # flutter_secure_storage for Gemini/OpenRouter keys
└── features/
    ├── live/      # Hero active card, live waveform, tentative/final feed, "↓ Live" pill
    ├── history/   # Expandable session cards, audio playback, search, TXT/JSON export
    ├── ai/        # Opt-in Gemini / OpenRouter summarizer, model browser, connection tester
    └── lab/       # Bento metric tiles (decode RTF, latency p50/p95, RAM) + WAV replay bench

```

### Key Dependencies (`pubspec.yaml`)

* **State Management:** `flutter_riverpod`
* **Speech & Translation:** `sherpa_onnx`, `google_mlkit_translation`
* **Audio & Background:** `record`, `audio_session`, `flutter_background_service` (Android), `just_audio` (History playback)
* **UI & Motion:** `google_fonts`, `phosphoricons_flutter`, `flutter_animate`
* **Storage & Networking:** `path_provider`, `flutter_secure_storage`, `dio` (for in-app model downloads with progress)

---

## 4. Phased Implementation Plan

### Phase 0: Design System & Component Gallery (UI First)

* **Goal:** Establish visual craft before wiring native audio engines.
* **Tasks:**
1. Scaffold the Flutter project and configure `AppTheme`, `AuraScaffold`, `BentoCard`, `PillChip`, and `FloatingNavBar` matching `docs/design-reference.png`.
2. Build a hidden `/design-gallery` route displaying all core widgets (Dark Hero Card, 2-Column Bento Stat Tiles, Caption Bubble states: tentative vs. finalized, Pill Selectors, Floating Nav).
3. **Self-Critique Gate:** Audit spacing, contrast, and typography weights against `Refactoring UI` and `Better Typography` rules before proceeding.



### Phase 1: Native Audio & Background Execution Layer

* **Goal:** Guarantee zero-drop 16 kHz audio capture on both iOS and Android, including with the screen locked.
* **Tasks:**
1. Implement `AudioRecorderService` writing raw PCM frames directly to `audio.wav` while broadcasting a `Stream<Float32List>` to the VAD pipeline.
2. Configure Android `FOREGROUND_SERVICE_MICROPHONE` + `WAKE_LOCK` and iOS `UIBackgroundModes: [audio]` (`AVAudioSessionCategory.playAndRecord` with `.defaultToSpeaker` and `.allowBluetooth`).
3. Build the `Silero VAD v5` + `≤ 6s` padded chunker with unit tests verifying chunk boundary splits.



### Phase 2: Isolate Inference (`sherpa_onnx` + ML Kit) & Model Manager

* **Goal:** Keep UI frame times under `8ms` (120fps) during heavy ONNX speech decoding.
* **Tasks:**
1. Spawn a long-lived `Isolate` (`AsrIsolateWorker`) that loads GigaAM v3 (`transducer` or `ctc`) and processes audio chunks off the main UI thread.
2. Implement `TranslationService` using `google_mlkit_translation` with automatic `RU → EN → ID` pivoting and local model availability checks.
3. Build `ModelManager` so users can download GigaAM v3 and Silero VAD models in-app with a progress bar and SHA-256 verification (eliminating the desktop `adb push` requirement).



### Phase 3: Feature Screens & Micro-Interactions

* **Goal:** Wire the 4 primary tabs (`Live`, `History`, `AI`, `Lab`) with Emil Kowalski-inspired motion physics (`200–280ms`, `Curves.easeOutCubic`, subtle spring transitions).
* **Tasks:**
1. **Live Tab:** Dark `#141416` top control card (recording timer in tabular figures, live amplitude bars, `Stop` and `✦ Summary` butter-yellow pill button), filter pills for `RU / EN / ID`, auto-scrolling caption stream with smooth tentative-to-final crossfade, and floating `↓ Live` jump pill when scrolled up.
2. **History Tab:** Chronological Bento cards showing auto-generated title, date, duration, expandable transcript view, and `TXT` / `JSON` export.
3. **AI Tab:** Clean API key setup (`flutter_secure_storage`), provider switch (Gemini / OpenRouter), live model list fetcher, and test connection action.
4. **Lab Tab:** 2-column Bento stat cards (`Decode Speed`, `Median Latency`, `Queue Depth`, `Resident RAM`) and an interactive WAV file replay benchmark runner.



### Phase 4: Verification & Release Readiness

* **Before release:** go through [BACKLOG.md](BACKLOG.md) (user requests, device testing, open findings).
* **Tasks:**
1. Run a 45-minute sustained lecture replay benchmark on physical hardware to verify thermal stability, memory ceiling (`< 600 MB`), and zero queue buildup.
2. Verify crash recovery (force-kill mid-recording and confirm `audio.wav` + `results.jsonl` remain intact in `History`).
3. Configure `flutter_launcher_icons` and `flutter_native_splash` using the vector waveform icon.
