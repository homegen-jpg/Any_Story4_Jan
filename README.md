# StoryVoice — Pleasant Conversational Voices for AnyStories on iOS

StoryVoice is a native iOS 16+ **Speech Synthesis Provider (`AVSpeechSynthesisProviderAudioUnit`)** app that registers warm, natural, on-device neural voices directly into **iOS Spoken Content**, so you can listen to **AnyStories** chapters with expressive, non-robotic narration via **Speak Screen**—100% offline with zero subscription or API fees.

---

## Why It Sounds Natural (Anti-Robotic Pipeline)

Rather than feeding raw text straight into a speech synthesizer, every story passage passes through a dedicated narration pipeline shared by both the preview app and the iOS system extension:

1. **SSML Parser (`SSMLParser.swift`)**: Honors iOS speaking-rate changes (`<prosody rate="...">`) and pauses (`<break time="..."/>`) with resilient plain-text fallback.
2. **Story Preprocessor (`StoryTextPreprocessor.swift`)**:
   - Turns scene dividers (`***`, `---`, `~~~`, `• • •`) into natural chapter pauses instead of reading punctuation aloud.
   - Strips markdown emphasis (`*italics*`, `**bold**`) while keeping the spoken words intact.
   - Normalizes smart quotes, ellipses, and converts em-dashes (`—`, `--`) into gentle conversational pauses.
   - Converts ALL-CAPS headers like `CHAPTER TWELVE` or `SUDDENLY` into natural spoken casing while preserving real acronyms (`FBI`, `CIA`, `NYC`, `DNA`, `TV`, `ID`, etc.).
3. **Narrative Chunker (`StoryChunker.swift`)**:
   - Splits long chapters into breathable conversational units (≤ 220 chars) so playback starts quickly and memory stays low inside the iOS Audio Unit extension.
   - Protects abbreviations (`Dr.`, `Mr.`, `Mrs.`, `Ms.`, `St.`, `a.m.`) from false mid-sentence stops.
   - Adds tuned breath pauses between **sentences**, **quoted dialogue turns**, **paragraphs**, and **scene breaks**.
4. **On-Device Neural Voices (`SherpaTTSEngine.swift`)**:
   - **Kokoro-82M INT8 (Recommended — ~99 MB offline pack)**: 10 warm US & British storytelling voices (*Bella, Nicole, Sarah, Sky, Adam, Michael, Emma, Isabella, George, Lewis*).
   - **Piper FP16 Low-RAM Fallback Packs (~34 MB each)**: *Lessac, Amy, and Ryan*—ideal if an older iPhone's Audio Unit extension memory budget restricts larger models.
   - Pinned to **`sherpa-onnx` v1.13.8** (because `v2.0.0+` removed built-in `espeak-ng` and `piper-phonemize` needed by Kokoro and Piper English models).
5. **Warmth & Mastering (`AudioWarmthProcessor.swift`)**:
   - Trims excessive model dead-air while keeping a 25 ms breath margin.
   - Optional **Gentle Warmth** or **Cozy Night** tone filter softens harsh high-frequency neural sibilance.
   - Smooth RMS loudness normalization with `tanh` soft-limiting prevents jarring volume jumps across dialogue.
   - 8 ms raised-cosine fade-in/fade-out prevents clicks or pops between chunks.

---

## Project Structure

```text
StoryVoiceProvider/
├── project.yml                         # XcodeGen specification (iOS 16+, Swift 5.9)
├── scripts/fetch-ios-deps.sh           # Downloads sherpa-onnx v1.13.8 & ONNX Runtime XCFrameworks
├── .github/workflows/ios-build.yml     # Cloud macOS build -> StoryVoice-unsigned.ipa artifact
├── Shared/
│   ├── Models/
│   │   ├── VoiceCatalog.swift          # Curated Kokoro & Piper storytelling voice catalog
│   │   └── ProsodySettings.swift       # Pace, pauses, warmth filter, and smoothing settings
│   ├── Storage/
│   │   └── AppGroupStorage.swift       # Shared App Group container (group.com.storyvoice.provider)
│   ├── Pipeline/
│   │   ├── SSMLParser.swift
│   │   ├── StoryTextPreprocessor.swift
│   │   ├── StoryChunker.swift
│   │   ├── PCMResampler.swift
│   │   └── AudioWarmthProcessor.swift
│   └── Engine/
│       ├── SherpaTTSEngine.swift       # C-interop wrapper over SherpaOnnxC v1.13.8
│       └── ModelDownloadManager.swift  # Downloads & extracts .tar.bz2 packs via SWCompression
├── StoryVoiceExtension/
│   ├── Info.plist                      # Audio Unit Speech Synthesizer (type: ausp)
│   ├── StoryVoiceExtension.entitlements
│   ├── AudioUnitFactory.swift          # AUAudioUnitFactory principal class
│   ├── StorySpeechAudioUnit.swift      # AVSpeechSynthesisProviderAudioUnit subclass
│   └── PCMChunkQueue.swift             # Zero-allocation-pull Float32 ring buffer
├── StoryVoiceApp/
│   ├── Info.plist
│   ├── StoryVoiceApp.entitlements
│   ├── StoryVoiceApp.swift
│   ├── ContentView.swift
│   ├── Audio/StoryAuditionPlayer.swift # Live in-app preview & AVSpeechSynthesizer test
│   └── Views/
│       ├── VoiceLibraryView.swift
│       ├── StoryToneSettingsView.swift
│       └── AnyStoriesGuideView.swift
└── StoryVoiceTests/
    └── StoryPipelineTests.swift        # Unit tests for SSML, preprocessing, chunking, resampling, DSP
```

---

## Building Without a Mac (From Windows)

Because iOS apps require Xcode on macOS to compile, this project includes a ready-to-run **GitHub Actions workflow** (`.github/workflows/ios-build.yml`):

1. Create a new GitHub repository and upload this `StoryVoiceProvider` folder to its `main` branch.
2. Go to the repository's **Actions** tab. The **Build iOS StoryVoice IPA** workflow will automatically:
   - Run on `macos-15`
   - Install `xcodegen`
   - Download `sherpa-onnx` **v1.13.8** and ONNX Runtime **v1.28.2** static iOS XCFrameworks
   - Generate `StoryVoiceProvider.xcodeproj`
   - Run `StoryVoiceTests` on an iOS Simulator
   - Build and package **`StoryVoice-unsigned.ipa`**
3. Download `StoryVoice-unsigned-ipa` from the finished workflow run's **Artifacts** section.

---

## Installing on Your iPhone From Windows

Use **Sideloadly** or **AltStore** on Windows:

1. If you use a free Apple ID with Sideloadly/AltStore, update the bundle identifier prefix (`com.storyvoice.provider`) and App Group ID (`group.com.storyvoice.provider`) to your own unique prefix before building—or let Sideloadly rewrite bundle IDs automatically. *Note: App Extensions require the host app and extension to share the same App Group entitlement, which paid Apple Developer accounts support directly; free Apple IDs refresh every 7 days.*
2. Open **Sideloadly**, drag `StoryVoice-unsigned.ipa` in, connect your iPhone via USB, enter your Apple ID, and click **Start**.
3. On your iPhone, go to **Settings → General → VPN & Device Management** and trust your developer profile.

---

## Listening Inside AnyStories

1. Open **StoryVoice** on your iPhone.
2. In the **Narrators** tab, download the **Kokoro Conversational Pack** (~99 MB, recommended) or a **Low-RAM Piper** pack (~34 MB). Toggle on your favorite narrators and tap **Preview Voice** to audition them.
3. Tune warmth and pacing in the **Story Tone** tab (default: *Gentle Warmth*, *0.95x* pace).
4. Open iPhone **Settings → Accessibility → Spoken Content → Voices → English** and select a **StoryVoice** narrator (for example, *StoryVoice — Bella*).
5. Switch on **Speak Screen** in **Settings → Accessibility → Spoken Content**.
6. Open **AnyStories**, open any chapter, and **swipe down with two fingers from the very top edge of your screen**.

> **Note:** Because iOS sandboxes every app, a third-party app cannot replace AnyStories' own proprietary cloud audio player or pre-recorded audiobooks. iOS Speak Screen reads chapter text right inside AnyStories using your registered StoryVoice narrator.

---

## Troubleshooting

- **Narrator switches back to Siri mid-chapter:** iOS enforces strict RAM limits on `AVSpeechSynthesisProviderAudioUnit` extensions. Switch to one of the **34 MB Low-RAM Piper packs** (*Lessac*, *Amy*, or *Ryan*) in the **Narrators** tab.
- **StoryVoice doesn't appear under Settings → Spoken Content → Voices:** Open **StoryVoice**, tap the **Sync** button in the top-right corner of **Narrators**, or use **Test iOS System Voice Integration** in the **AnyStories** tab, then force-close and reopen iOS **Settings**.
