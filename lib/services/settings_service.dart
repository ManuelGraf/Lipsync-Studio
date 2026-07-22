import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/mouth_shape.dart';

/// Persisted app settings: tool paths, mouth-shape mapping, last fps.
/// Stored as a single JSON file in the platform app-support directory.
class AppSettings {
  AppSettings({
    this.ffmpegPath,
    this.ffprobePath,
    this.rhubarbPath,
    this.whisperPath,
    this.whisperModel = 'small.en',
    this.whisperModelDir,
    List<MouthShape>? mouthShapes,
    this.eyeBlinkPath,
    this.bodyShapePath,
    this.blinkIntervalMs = 4000,
    this.blinkMs = 120,
    this.fps = 60,
  }) : mouthShapes = mouthShapes ?? [];

  String? ffmpegPath;
  String? ffprobePath;
  String? rhubarbPath;

  /// Path to the Faster-Whisper binary (`whisper-faster.exe`).
  String? whisperPath;

  /// Faster-Whisper model NAME, e.g. `small.en`, `medium`, `large-v3`.
  String whisperModel;

  /// Directory where Faster-Whisper caches CTranslate2 models (optional).
  String? whisperModelDir;

  List<MouthShape> mouthShapes;

  /// Absolute path to the transparent eye-blink PNG (optional layer).
  String? eyeBlinkPath;

  /// Absolute path to the body PNG (optional base layer).
  String? bodyShapePath;

  /// Milliseconds between the start of one auto-generated blink and the next.
  int blinkIntervalMs;

  /// Duration of each blink, in milliseconds.
  int blinkMs;

  int fps;

  Map<String, dynamic> toJson() => {
        'ffmpegPath': ffmpegPath,
        'ffprobePath': ffprobePath,
        'rhubarbPath': rhubarbPath,
        'whisperPath': whisperPath,
        'whisperModel': whisperModel,
        'whisperModelDir': whisperModelDir,
        'mouthShapes': mouthShapes.map((s) => s.toJson()).toList(),
        'eyeBlinkPath': eyeBlinkPath,
        'bodyShapePath': bodyShapePath,
        'blinkIntervalMs': blinkIntervalMs,
        'blinkMs': blinkMs,
        'fps': fps,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
        ffmpegPath: json['ffmpegPath'] as String?,
        ffprobePath: json['ffprobePath'] as String?,
        rhubarbPath: json['rhubarbPath'] as String?,
        whisperPath: json['whisperPath'] as String?,
        whisperModel: (json['whisperModel'] as String?) ?? 'small.en',
        whisperModelDir: json['whisperModelDir'] as String?,
        mouthShapes: (json['mouthShapes'] as List<dynamic>? ?? [])
            .map((e) => MouthShape.fromJson(e as Map<String, dynamic>))
            .toList(),
        eyeBlinkPath: json['eyeBlinkPath'] as String?,
        bodyShapePath: json['bodyShapePath'] as String?,
        blinkIntervalMs: (json['blinkIntervalMs'] as num?)?.toInt() ?? 4000,
        blinkMs: (json['blinkMs'] as num?)?.toInt() ?? 120,
        fps: (json['fps'] as num?)?.toInt() ?? 60,
      );

  /// Letter -> PNG path map for the FCPXML builder.
  Map<String, String> get shapePaths => {
        for (final s in mouthShapes) s.letter: s.path,
      };
}

/// Loads and saves [AppSettings] to disk.
class SettingsService {
  SettingsService._(this._file);

  final File _file;

  static Future<SettingsService> create() async {
    final dir = await getApplicationSupportDirectory();
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final file = File(p.join(dir.path, 'lipsync_studio_settings.json'));
    return SettingsService._(file);
  }

  String get filePath => _file.path;

  AppSettings load() {
    try {
      if (!_file.existsSync()) return AppSettings();
      final raw = _file.readAsStringSync();
      if (raw.trim().isEmpty) return AppSettings();
      return AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      // Corrupt settings shouldn't brick the app — start fresh.
      return AppSettings();
    }
  }

  void save(AppSettings settings) {
    const encoder = JsonEncoder.withIndent('  ');
    _file.writeAsStringSync(encoder.convert(settings.toJson()));
  }
}
