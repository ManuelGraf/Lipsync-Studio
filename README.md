# Lipsync Studio

A cross-platform Flutter **desktop** app that turns a video or audio file into
lipsync assets for video editing. Drop a file in, and get out:

1. **Rhubarb mouth-shape cues** (the raw lipsync JSON)
2. A **DaVinci Resolve–importable timeline** (FCPXML 1.9) where every cue is a
   cut referencing the matching mouth-shape PNG
3. A **word-level `.srt`** — one subtitle per word, like SubtitleEdit's
   "burst on word"

It's a GUI front-end around a pipeline of well-known command-line tools, so it
does no ML or media decoding itself — it orchestrates `ffmpeg`, `rhubarb`, and
`faster-whisper`, then does the timeline/subtitle authoring in pure Dart.

> ### ⚠️ This app is completely vibe coded
> Every line of this project was written by an AI agent (Claude Code) from
> natural-language prompts — design, Dart, the FCPXML/SRT logic, tests, and this
> README. It has been verified end-to-end against real media, but treat it
> accordingly.

---

## Capabilities

- **Drag-and-drop** a video or audio file (or click to browse). Anything
  `ffmpeg` can read is accepted.
- **Audio analysis** — extracts a temp WAV via `ffmpeg`, shows attributes from
  `ffprobe` (duration, sample rate, channels, codec, bitrate), and renders a
  **waveform** drawn from the raw PCM samples with a `CustomPainter` (no native
  waveform library).
- **Mouth-shape management** — drop in your `mouth-A.png … mouth-X.png` files.
  The letter is auto-detected from the filename (`mouth-<letter>.png`,
  case-insensitive) or assignable manually. The mapping **persists across
  restarts**, and the UI flags any letter the current cues need but lack.
- **Lipsync cues** — runs `rhubarb` on the extracted audio to get mouth-shape
  cues (`A B C D E F G H X`).
- **Transcription** — runs **Faster-Whisper** (the same engine SubtitleEdit
  uses) with forced-alignment word timestamps and Voice Activity Detection, so
  word timings actually fit the audio.
- **Three exports**, each enabled only once its data is available:
  - **Save lipsync JSON** — the raw Rhubarb output, byte-for-byte.
  - **Save DaVinci timeline** — a validated FCPXML 1.9 file. Import via
    *File → Import → Timeline → Import AAF, EDL, XML*.
  - **Export word SRT** — one numbered block per word.
- **Configurable FPS** baked into the exported FCPXML (default 60) — set it to
  match your DaVinci Resolve project.
- **Settings** — configure the path to each external tool and the Whisper
  model; everything is persisted to a single JSON file in the platform's
  app-support directory.

## How the FCPXML is built

Ported one-to-one from a tested Python script into Dart:

- One `<asset>` per distinct mouth-shape letter used, pointing at that PNG via a
  `file:///…` URI (paths percent-encoded, so `#` etc. survive).
- One shared `<format>` at `frameDuration="1/<fps>s"`, with width/height read
  straight from a PNG's IHDR chunk (no image library).
- One `<video>` clip per cue with **exact rational** offsets/durations
  (e.g. `135/60s`, never a float), carrying the running frame position forward
  so rounding never drifts or leaves gaps/overlaps.
- The document is checked for well-formedness before it's handed back — DaVinci
  gives no useful error on malformed FCPXML.

## External tools (not bundled)

The app shells out to these; it finds each on your `PATH` first, otherwise you
point at it in **Settings**:

| Tool | Used for |
|------|----------|
| [`ffmpeg`](https://ffmpeg.org/) / `ffprobe` | Audio extraction + attributes |
| [`rhubarb`](https://github.com/DanielSWolf/rhubarb-lip-sync) (Rhubarb Lip Sync) | Mouth-shape cues |
| [`whisper-faster`](https://github.com/Purfview/whisper-standalone-win) (Purfview Faster-Whisper) | Word-level transcription + VAD |

## Flutter / Dart dependencies

| Package | Purpose |
|---------|---------|
| [`desktop_drop`](https://pub.dev/packages/desktop_drop) | Drag-and-drop of files onto the window |
| [`file_picker`](https://pub.dev/packages/file_picker) | Native open/save/folder dialogs |
| [`path_provider`](https://pub.dev/packages/path_provider) | Locate the app-support / temp directories |
| [`path`](https://pub.dev/packages/path) | Path manipulation |
| [`cross_file`](https://pub.dev/packages/cross_file) | `XFile` abstraction used by `desktop_drop` |
| [`cupertino_icons`](https://pub.dev/packages/cupertino_icons) | Icons |
| [`flutter_lints`](https://pub.dev/packages/flutter_lints) | Lint rules (dev) |

State is a plain `ChangeNotifier` (`AppState`) — no state-management package.

## Getting started

```bash
flutter pub get
flutter run -d windows      # or: flutter build windows --release
```

Then open **Settings** and make sure `ffmpeg`, `rhubarb`, and the Faster-Whisper
binary are found (they show a green check), and set your Whisper model name
(e.g. `small.en`).

Built and verified on **Windows**; the code targets Flutter desktop
(Windows/macOS/Linux), but only the Windows target has been built and tested.

## Project structure

```
lib/
  main.dart              app entry + main screen, drop zones, sidebar, exports
  app_state.dart         ChangeNotifier orchestrating the pipeline
  models/                MouthCue/RhubarbResult, MouthShape, AudioInfo, TranscriptWord
  services/              tool_locator, ffmpeg, rhubarb, whisper, settings, waveform_reader
  export/                fcpxml_builder, srt_builder, png_size
  widgets/               waveform_view, mouth_shapes_panel, settings_dialog
tool/
  verify_pipeline.dart   end-to-end check: ffmpeg → rhubarb → FCPXML
  verify_whisper.dart    end-to-end check: Faster-Whisper → word SRT
test/
  widget_test.dart       unit tests for the SRT/FCPXML/cue logic
```

## Non-goals

No video preview/scrubbing, no in-app editing of cue timings, no batch
processing. Single file in, three exports out.
