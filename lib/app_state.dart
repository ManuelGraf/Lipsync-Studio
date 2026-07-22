import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'export/fcpxml_builder.dart';
import 'export/png_size.dart';
import 'export/srt_builder.dart';
import 'models/audio_info.dart';
import 'models/blink.dart';
import 'models/mouth_cue.dart';
import 'models/mouth_shape.dart';
import 'models/transcript_word.dart';
import 'services/ffmpeg_service.dart';
import 'services/playback_controller.dart';
import 'services/rhubarb_service.dart';
import 'services/settings_service.dart';
import 'services/tool_locator.dart';
import 'services/waveform_reader.dart';
import 'services/whisper_service.dart';

enum StageStatus { idle, running, done, error }

class StageState {
  StageStatus status = StageStatus.idle;
  String? error;

  void reset() {
    status = StageStatus.idle;
    error = null;
  }
}

/// Central app controller. Owns settings, resolved tool paths, the pipeline
/// runs, and exports. UI listens to this ChangeNotifier.
class AppState extends ChangeNotifier {
  late SettingsService _settingsService;
  AppSettings settings = AppSettings();

  /// Audio transport driving the timeline playhead and the live preview.
  final PlaybackController playback = PlaybackController();

  // Resolved executable paths (configured path or PATH lookup).
  String? ffmpegExe;
  String? ffprobeExe;
  String? rhubarbExe;
  String? whisperExe;

  // Current input.
  String? inputPath;
  String? _wavPath;

  // Pipeline outputs.
  AudioInfo? audioInfo;
  List<double>? waveformPeaks;
  RhubarbResult? rhubarbResult;
  List<TranscriptWord>? transcript;

  // Stage states.
  final extract = StageState();
  final rhubarb = StageState();
  final whisper = StageState();

  bool _initialized = false;
  bool get isInitialized => _initialized;

  String get settingsFilePath => _settingsService.filePath;

  Future<void> init() async {
    _settingsService = await SettingsService.create();
    settings = _settingsService.load();
    await resolveTools();
    _initialized = true;
    notifyListeners();
  }

  /// Resolves all four external tools against configured paths / PATH.
  Future<void> resolveTools() async {
    ffmpegExe = await ToolLocator.resolve(['ffmpeg'],
        configuredPath: settings.ffmpegPath);
    ffprobeExe = await ToolLocator.resolve(['ffprobe'],
        configuredPath: settings.ffprobePath);
    rhubarbExe = await ToolLocator.resolve(['rhubarb'],
        configuredPath: settings.rhubarbPath);
    whisperExe = await ToolLocator.resolve(
        ['whisper-faster', 'faster-whisper-xxl', 'faster-whisper'],
        configuredPath: settings.whisperPath);
    notifyListeners();
  }

  bool get ffmpegReady => ffmpegExe != null && ffprobeExe != null;
  bool get rhubarbReady => rhubarbExe != null;

  /// Faster-Whisper downloads its model on demand, so "ready" just needs the
  /// binary and a model name.
  bool get whisperReady =>
      whisperExe != null && settings.whisperModel.trim().isNotEmpty;

  // ---- Export enablement ----
  bool get canSaveJson => rhubarbResult != null;
  bool get canSaveTimeline =>
      rhubarbResult != null && _allUsedShapesMapped();
  bool get canSaveSrt => transcript != null && transcript!.isNotEmpty;

  bool _allUsedShapesMapped() {
    if (rhubarbResult == null) return false;
    final mapped = settings.shapePaths;
    for (final v in rhubarbResult!.usedValues) {
      final path = mapped[v];
      if (path == null || path.isEmpty) return false;
    }
    return true;
  }

  /// Letters used by the cues that have no PNG assigned yet.
  List<String> get missingShapeLetters {
    if (rhubarbResult == null) return const [];
    final mapped = settings.shapePaths;
    return rhubarbResult!.usedValues
        .where((v) => (mapped[v] ?? '').isEmpty)
        .toList();
  }

  // ---- Pipeline ----
  Future<void> loadFile(String path) async {
    await playback.pause();
    inputPath = path;
    _wavPath = null;
    audioInfo = null;
    waveformPeaks = null;
    rhubarbResult = null;
    transcript = null;
    extract.reset();
    rhubarb.reset();
    whisper.reset();
    notifyListeners();

    if (!ffmpegReady) {
      extract.status = StageStatus.error;
      extract.error = 'ffmpeg/ffprobe not found. Set their paths in Settings.';
      notifyListeners();
      return;
    }

    // 1) Extract audio + probe + waveform.
    extract.status = StageStatus.running;
    notifyListeners();
    try {
      final svc =
          FfmpegService(ffmpegPath: ffmpegExe!, ffprobePath: ffprobeExe!);
      audioInfo = await svc.probe(path);
      _wavPath = await svc.extractAudio(path);
      waveformPeaks = await compute(_peaksIsolate, _wavPath!);
      // Load the transport so the timeline + preview go live immediately.
      await playback.setSource(_wavPath!, audioInfo!.durationSeconds);
      extract.status = StageStatus.done;
      notifyListeners();
    } catch (e) {
      extract.status = StageStatus.error;
      extract.error = e.toString();
      notifyListeners();
      return;
    }

    // 2 + 3) Rhubarb and Whisper run concurrently in the background.
    await Future.wait([_runRhubarb(), _runWhisper()]);
  }

  Future<void> _runRhubarb() async {
    if (_wavPath == null) return;
    if (!rhubarbReady) {
      rhubarb.status = StageStatus.error;
      rhubarb.error = 'rhubarb not found. Set its path in Settings.';
      notifyListeners();
      return;
    }
    rhubarb.status = StageStatus.running;
    notifyListeners();
    try {
      final svc = RhubarbService(rhubarbPath: rhubarbExe!);
      rhubarbResult = await svc.run(_wavPath!);
      rhubarb.status = StageStatus.done;
    } catch (e) {
      rhubarb.status = StageStatus.error;
      rhubarb.error = e.toString();
    }
    notifyListeners();
  }

  Future<void> _runWhisper() async {
    if (_wavPath == null) return;
    if (!whisperReady) {
      whisper.status = StageStatus.error;
      whisper.error = whisperExe == null
          ? 'Faster-Whisper binary not found. Set it in Settings.'
          : 'Whisper model not set. Configure it in Settings.';
      notifyListeners();
      return;
    }
    whisper.status = StageStatus.running;
    notifyListeners();
    try {
      final svc = WhisperService(
        whisperPath: whisperExe!,
        model: settings.whisperModel,
        modelDir: settings.whisperModelDir,
      );
      transcript = await svc.transcribe(_wavPath!);
      whisper.status = StageStatus.done;
    } catch (e) {
      whisper.status = StageStatus.error;
      whisper.error = e.toString();
    }
    notifyListeners();
  }

  // ---- Mouth shapes ----
  void addMouthShapes(List<String> paths) {
    for (final path in paths) {
      if (p.extension(path).toLowerCase() != '.png') continue;
      final letter = MouthShape.detectLetter(path) ?? _firstFreeLetter();
      // Replace an existing shape with the same letter.
      settings.mouthShapes.removeWhere((s) => s.letter == letter);
      settings.mouthShapes.add(MouthShape(letter: letter, path: path));
    }
    settings.mouthShapes.sort((a, b) => a.letter.compareTo(b.letter));
    _persist();
  }

  void setMouthLetter(MouthShape shape, String letter) {
    // Free the letter from any other shape.
    settings.mouthShapes
        .removeWhere((s) => s.letter == letter && s != shape);
    shape.letter = letter;
    settings.mouthShapes.sort((a, b) => a.letter.compareTo(b.letter));
    _persist();
  }

  void removeMouthShape(MouthShape shape) {
    settings.mouthShapes.remove(shape);
    _persist();
  }

  String _firstFreeLetter() {
    final used = settings.mouthShapes.map((s) => s.letter).toSet();
    return kMouthLetters.firstWhere((l) => !used.contains(l),
        orElse: () => 'X');
  }

  // ---- Eye-blink + body layers ----
  void setEyeBlink(String path) {
    if (p.extension(path).toLowerCase() != '.png') return;
    settings.eyeBlinkPath = path;
    _persist();
  }

  void clearEyeBlink() {
    settings.eyeBlinkPath = null;
    _persist();
  }

  void setBodyShape(String path) {
    if (p.extension(path).toLowerCase() != '.png') return;
    settings.bodyShapePath = path;
    _persist();
  }

  void clearBodyShape() {
    settings.bodyShapePath = null;
    _persist();
  }

  void setBlinkInterval(int ms) {
    if (ms <= 0) return;
    settings.blinkIntervalMs = ms;
    _persist();
  }

  void setBlinkDuration(int ms) {
    if (ms <= 0) return;
    settings.blinkMs = ms;
    _persist();
  }

  /// Auto-generated blink cues for the current clip length, or empty if there's
  /// no clip loaded yet.
  List<BlinkCue> get blinkCues {
    final dur = audioInfo?.durationSeconds ?? 0;
    if (dur <= 0) return const [];
    return generateBlinks(dur,
        intervalMs: settings.blinkIntervalMs, blinkMs: settings.blinkMs);
  }

  /// All PNG paths currently assigned across every layer.
  List<String> get _allAssetPaths => [
        for (final s in settings.mouthShapes) s.path,
        if ((settings.eyeBlinkPath ?? '').isNotEmpty) settings.eyeBlinkPath!,
        if ((settings.bodyShapePath ?? '').isNotEmpty) settings.bodyShapePath!,
      ];

  /// Non-blocking warning if assigned PNGs don't all share the same pixel size
  /// (they must, so the layers overlay perfectly in the export). Null if fine.
  String? get assetSizeWarning {
    final sizes = <String>{};
    for (final path in _allAssetPaths) {
      try {
        final s = readPngSize(path);
        sizes.add('${s.width}x${s.height}');
      } catch (_) {
        // Ignore unreadable files here; the export path reports those.
      }
    }
    if (sizes.length <= 1) return null;
    return 'Layer PNGs have different sizes (${sizes.join(", ")}). '
        'Use one common size so they overlay correctly.';
  }

  // ---- Settings mutations ----
  void setFps(int fps) {
    settings.fps = fps;
    _persist();
  }

  Future<void> updateToolPaths({
    String? ffmpeg,
    String? ffprobe,
    String? rhubarb,
    String? whisper,
    String? whisperModel,
    String? whisperModelDir,
  }) async {
    settings.ffmpegPath = _blankToNull(ffmpeg);
    settings.ffprobePath = _blankToNull(ffprobe);
    settings.rhubarbPath = _blankToNull(rhubarb);
    settings.whisperPath = _blankToNull(whisper);
    final model = _blankToNull(whisperModel);
    if (model != null) settings.whisperModel = model;
    settings.whisperModelDir = _blankToNull(whisperModelDir);
    _settingsService.save(settings);
    await resolveTools();
  }

  String? _blankToNull(String? v) =>
      (v == null || v.trim().isEmpty) ? null : v.trim();

  void _persist() {
    _settingsService.save(settings);
    notifyListeners();
  }

  // ---- Exports ----
  String buildFcpxml() {
    final builder = FcpxmlBuilder(
      result: rhubarbResult!,
      shapePaths: settings.shapePaths,
      fps: settings.fps,
      projectName: inputPath == null
          ? 'lipsync'
          : p.basenameWithoutExtension(inputPath!),
      bodyPath: (settings.bodyShapePath ?? '').isEmpty
          ? null
          : settings.bodyShapePath,
      eyePath:
          (settings.eyeBlinkPath ?? '').isEmpty ? null : settings.eyeBlinkPath,
      blinkCues: blinkCues,
      durationSec: audioInfo?.durationSeconds ?? 0,
    );
    return builder.build();
  }

  String buildSrt() => SrtBuilder(transcript!).build();

  String get rhubarbRawJson => rhubarbResult!.rawJson;

  String defaultExportName(String extension) {
    final base = inputPath == null
        ? 'lipsync'
        : p.basenameWithoutExtension(inputPath!);
    return '$base$extension';
  }

  @override
  void dispose() {
    playback.dispose();
    super.dispose();
  }
}

/// Top-level for compute(): reads waveform peaks off the UI isolate.
List<double> _peaksIsolate(String wavPath) => readWaveformPeaks(wavPath);
