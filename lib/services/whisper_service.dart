import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/transcript_word.dart';
import 'ffmpeg_service.dart';

/// Wraps Purfview's standalone Faster-Whisper (`whisper-faster.exe`), the same
/// engine SubtitleEdit uses. Faster-Whisper does forced-alignment word
/// timestamps and VAD, giving far better word-to-audio fit than raw whisper.cpp.
///
/// Model is referenced by NAME (e.g. `small.en`), not a file path — the binary
/// downloads/caches the CTranslate2 model into [modelDir] on first use.
class WhisperService {
  WhisperService({
    required this.whisperPath,
    required this.model,
    this.modelDir,
    this.language = 'en',
    this.vad = true,
  });

  final String whisperPath;
  final String model;
  final String? modelDir;
  final String language;
  final bool vad;

  Future<List<TranscriptWord>> transcribe(String wavPath) async {
    final tempDir = await getTemporaryDirectory();
    final outDir = Directory(p.join(tempDir.path, 'lipsync_studio', 'whisper'));
    if (outDir.existsSync()) {
      // Clear stale output so we never read a previous run's JSON.
      outDir.deleteSync(recursive: true);
    }
    outDir.createSync(recursive: true);

    final args = <String>[
      wavPath,
      '--model', model,
      if (modelDir != null && modelDir!.trim().isNotEmpty) ...[
        '--model_dir', modelDir!,
      ],
      '--language', language,
      '--word_timestamps', 'true',
      '--vad_filter', vad ? 'true' : 'false',
      '--output_format', 'json',
      '--output_dir', outDir.path,
    ];

    final result = await Process.run(whisperPath, args);
    if (result.exitCode != 0) {
      throw MediaToolException('whisper (faster-whisper) failed:\n${result.stderr}');
    }

    // Output is <input-basename>.json in outDir.
    final jsonName = '${p.basenameWithoutExtension(wavPath)}.json';
    final jsonFile = File(p.join(outDir.path, jsonName));
    if (!jsonFile.existsSync()) {
      // Fall back to any .json the run produced.
      final any = outDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.toLowerCase().endsWith('.json'))
          .toList();
      if (any.isEmpty) {
        throw MediaToolException(
            'whisper reported success but no JSON output was found.');
      }
      return _parse(any.first.readAsStringSync());
    }
    return _parse(jsonFile.readAsStringSync());
  }

  List<TranscriptWord> _parse(String rawJson) {
    final data = jsonDecode(rawJson) as Map<String, dynamic>;
    final segments = data['segments'] as List<dynamic>? ?? [];
    final words = <TranscriptWord>[];
    for (final seg in segments) {
      final m = seg as Map<String, dynamic>;
      final wordList = m['words'] as List<dynamic>?;
      if (wordList == null) continue;
      for (final w in wordList) {
        final wm = w as Map<String, dynamic>;
        final text = (wm['word'] as String? ?? '').trim();
        if (text.isEmpty) continue;
        final start = (wm['start'] as num?)?.toDouble();
        final end = (wm['end'] as num?)?.toDouble();
        if (start == null || end == null) continue;
        words.add(TranscriptWord(text: text, start: start, end: end));
      }
    }
    if (words.isEmpty) {
      throw MediaToolException('whisper produced no word-level timestamps.');
    }
    return words;
  }
}
