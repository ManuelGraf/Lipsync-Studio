import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/audio_info.dart';

class MediaToolException implements Exception {
  MediaToolException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Wraps ffmpeg (audio extraction) and ffprobe (attribute reading).
class FfmpegService {
  FfmpegService({required this.ffmpegPath, required this.ffprobePath});

  final String ffmpegPath;
  final String ffprobePath;

  /// Extracts audio from [inputPath] to a temp WAV (mono, 16-bit PCM, 44.1kHz)
  /// and returns the WAV path. Overwrites any previous extraction.
  Future<String> extractAudio(String inputPath) async {
    final tempDir = await getTemporaryDirectory();
    final outDir = Directory(p.join(tempDir.path, 'lipsync_studio'));
    if (!outDir.existsSync()) outDir.createSync(recursive: true);
    final base = p.basenameWithoutExtension(inputPath);
    final outPath = p.join(outDir.path, '${base}_extracted.wav');

    final result = await Process.run(ffmpegPath, [
      '-y',
      '-i', inputPath,
      '-ac', '1', // mono
      '-ar', '44100', // 44.1 kHz
      '-c:a', 'pcm_s16le', // 16-bit PCM
      '-vn', // no video
      outPath,
    ]);

    if (result.exitCode != 0) {
      throw MediaToolException(
          'ffmpeg failed to extract audio:\n${result.stderr}');
    }
    if (!File(outPath).existsSync()) {
      throw MediaToolException('ffmpeg reported success but no WAV was written.');
    }
    return outPath;
  }

  /// Reads audio-track attributes from [inputPath] via ffprobe.
  Future<AudioInfo> probe(String inputPath) async {
    final result = await Process.run(ffprobePath, [
      '-v', 'quiet',
      '-print_format', 'json',
      '-show_streams',
      '-show_format',
      '-select_streams', 'a:0',
      inputPath,
    ]);

    if (result.exitCode != 0) {
      throw MediaToolException('ffprobe failed:\n${result.stderr}');
    }

    final data = jsonDecode(result.stdout as String) as Map<String, dynamic>;
    final streams = data['streams'] as List<dynamic>? ?? [];
    if (streams.isEmpty) {
      throw MediaToolException('No audio stream found in the file.');
    }
    final s = streams.first as Map<String, dynamic>;
    final format = data['format'] as Map<String, dynamic>? ?? {};

    double parseDouble(dynamic v) =>
        v == null ? 0 : double.tryParse(v.toString()) ?? 0;
    int? parseInt(dynamic v) => v == null ? null : int.tryParse(v.toString());

    // Duration can live on the stream or the container.
    final duration = parseDouble(s['duration']) > 0
        ? parseDouble(s['duration'])
        : parseDouble(format['duration']);
    final bitRate =
        parseInt(s['bit_rate']) ?? parseInt(format['bit_rate']);

    return AudioInfo(
      durationSeconds: duration,
      sampleRate: parseInt(s['sample_rate']) ?? 0,
      channels: parseInt(s['channels']) ?? 0,
      codec: (s['codec_name'] as String?) ?? 'unknown',
      bitRate: bitRate,
    );
  }
}
