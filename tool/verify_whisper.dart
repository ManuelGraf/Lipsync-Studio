// Verifies the Faster-Whisper -> word-SRT path using the real whisper-faster
// binary, the real model, and the package's own JSON parsing + SrtBuilder.
//
// Usage:
//   dart run tool/verify_whisper.dart <whisper-faster> <model-name> <wav> <out-dir> [model-dir]
import 'dart:convert';
import 'dart:io';

import 'package:lipsync_studio/export/srt_builder.dart';
import 'package:lipsync_studio/models/transcript_word.dart';

Future<void> main(List<String> args) async {
  final whisper = args[0], model = args[1], wav = args[2];
  final outDir = Directory(args[3])..createSync(recursive: true);
  final modelDir = args.length > 4 ? args[4] : null;

  var failures = 0;
  void check(String label, bool ok, [String d = '']) {
    stdout.writeln('${ok ? "PASS" : "FAIL"}  $label${d.isEmpty ? "" : "  — $d"}');
    if (!ok) failures++;
  }

  // Same invocation WhisperService issues.
  final r = await Process.run(whisper, [
    wav,
    '--model', model,
    if (modelDir != null) ...['--model_dir', modelDir],
    '--language', 'en',
    '--word_timestamps', 'true',
    '--vad_filter', 'true',
    '--output_format', 'json',
    '--output_dir', outDir.path,
  ]);
  check('faster-whisper ran', r.exitCode == 0, 'exit ${r.exitCode}');

  final jsonName = '${_baseNoExt(wav)}.json';
  final jsonFile = File('${outDir.path}/$jsonName');
  check('whisper JSON written', jsonFile.existsSync(), jsonFile.path);
  if (!jsonFile.existsSync()) exit(1);

  // Parse exactly like WhisperService: flatten segments[].words[].
  final data = jsonDecode(jsonFile.readAsStringSync()) as Map<String, dynamic>;
  final segments = data['segments'] as List<dynamic>? ?? [];
  final words = <TranscriptWord>[];
  for (final seg in segments) {
    final m = seg as Map<String, dynamic>;
    final wl = m['words'] as List<dynamic>?;
    if (wl == null) continue;
    for (final w in wl) {
      final wm = w as Map<String, dynamic>;
      final text = (wm['word'] as String? ?? '').trim();
      if (text.isEmpty) continue;
      final s = (wm['start'] as num?)?.toDouble();
      final e = (wm['end'] as num?)?.toDouble();
      if (s == null || e == null) continue;
      words.add(TranscriptWord(text: text, start: s, end: e));
    }
  }
  check('parsed word-level entries', words.isNotEmpty, '${words.length} words');

  final srt = SrtBuilder(words).build();
  File('${outDir.path}/verify_whisper_fasterwhisper.srt').writeAsStringSync(srt);

  final blocks = RegExp(r'\n\n').allMatches('$srt\n').length;
  check('SRT one block per word', blocks == words.length,
      '$blocks blocks, ${words.length} words');

  // Monotonic, non-degenerate timing sanity: every word end >= start.
  final sane = words.every((w) => w.end >= w.start);
  check('word timings non-degenerate (end >= start)', sane);

  stdout.writeln('\n--- first 6 SRT blocks ---');
  stdout.writeln(srt.split('\n').take(24).join('\n'));

  stdout.writeln('\n${failures == 0 ? "ALL WHISPER CHECKS PASSED" : "$failures FAILED"}');
  exit(failures == 0 ? 0 : 1);
}

String _baseNoExt(String path) {
  final name = path.split(RegExp(r'[\\/]')).last;
  final dot = name.lastIndexOf('.');
  return dot <= 0 ? name : name.substring(0, dot);
}
