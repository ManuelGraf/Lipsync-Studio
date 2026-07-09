// End-to-end verification of the Lipsync Studio pipeline against real files,
// using the exact package code the app uses (pure, Flutter-free parts) plus
// direct ffmpeg/rhubarb calls (the same commands the services issue).
//
// Usage:
//   dart run tool/verify_pipeline.dart <input-media> <mouth-png-dir> <out-dir>
import 'dart:convert';
import 'dart:io';

import 'package:lipsync_studio/export/fcpxml_builder.dart';
import 'package:lipsync_studio/export/srt_builder.dart';
import 'package:lipsync_studio/models/mouth_cue.dart';
import 'package:lipsync_studio/models/mouth_shape.dart';
import 'package:lipsync_studio/models/transcript_word.dart';
import 'package:lipsync_studio/services/waveform_reader.dart';

Future<void> main(List<String> args) async {
  if (args.length < 3) {
    stderr.writeln(
        'Usage: dart run tool/verify_pipeline.dart <input> <mouth-dir> <out-dir>');
    exit(2);
  }
  final input = args[0];
  final mouthDir = args[1];
  final outDir = Directory(args[2])..createSync(recursive: true);

  var failures = 0;
  void check(String label, bool ok, [String detail = '']) {
    stdout.writeln('${ok ? "PASS" : "FAIL"}  $label${detail.isEmpty ? "" : "  — $detail"}');
    if (!ok) failures++;
  }

  // 1) ffmpeg: extract audio to WAV (mono, 16-bit, 44.1kHz).
  final wav = '${outDir.path}/verify_extracted.wav';
  final ff = await Process.run('ffmpeg', [
    '-y', '-i', input, '-ac', '1', '-ar', '44100',
    '-c:a', 'pcm_s16le', '-vn', wav,
  ]);
  check('ffmpeg audio extraction', ff.exitCode == 0 && File(wav).existsSync(),
      'exit ${ff.exitCode}');

  // 2) ffprobe: audio attributes.
  final probe = await Process.run('ffprobe', [
    '-v', 'quiet', '-print_format', 'json', '-show_streams',
    '-select_streams', 'a:0', wav,
  ]);
  final probeOk = probe.exitCode == 0 &&
      (jsonDecode(probe.stdout as String)['streams'] as List).isNotEmpty;
  check('ffprobe audio stream', probeOk);

  // 3) Waveform peaks read directly in Dart.
  final peaks = readWaveformPeaks(wav);
  final hasSignal = peaks.any((p) => p > 0.001);
  check('waveform peaks non-zero', hasSignal,
      '${peaks.length} peaks, max ${peaks.fold<double>(0, (a, b) => b > a ? b : a).toStringAsFixed(3)}');

  // 4) rhubarb: mouth cues.
  final rh = await Process.run('rhubarb', ['-f', 'json', wav]);
  check('rhubarb ran', rh.exitCode == 0, 'exit ${rh.exitCode}');
  RhubarbResult? result;
  if (rh.exitCode == 0) {
    result = RhubarbResult.fromRawJson((rh.stdout as String).trim());
    check('rhubarb cues parsed', result.cues.isNotEmpty,
        '${result.cues.length} cues, values ${result.usedValues}');
    // Save raw JSON.
    File('${outDir.path}/verify_lipsync.json').writeAsStringSync(result.rawJson);
    check('lipsync JSON parseable + non-empty',
        (jsonDecode(result.rawJson)['mouthCues'] as List).isNotEmpty);
  }

  // 5) FCPXML from real mouth PNGs.
  if (result != null) {
    final shapePaths = <String, String>{};
    for (final letter in kMouthLetters) {
      final path = '$mouthDir/mouth-$letter.png';
      if (File(path).existsSync()) shapePaths[letter] = path;
    }
    check('mouth PNGs found for used cues',
        result.usedValues.every((v) => shapePaths.containsKey(v)),
        'have ${shapePaths.keys.toList()..sort()}');
    try {
      final builder = FcpxmlBuilder(
          result: result, shapePaths: shapePaths, fps: 60, projectName: 'verify');
      final xml = builder.build(); // throws if malformed
      final fcpxmlPath = '${outDir.path}/verify.fcpxml';
      File(fcpxmlPath).writeAsStringSync(xml);
      check('FCPXML built + well-formed', xml.contains('<fcpxml version="1.9">'),
          '${builder.clipCount} clips');
      // Frame-accuracy spot check: offsets are rational "/60s", never floats.
      check('FCPXML offsets are exact rationals',
          !RegExp(r'offset="\d+\.\d+').hasMatch(xml) &&
              RegExp(r'offset="\d+/60s"').hasMatch(xml));
      // No gaps/overlaps: each clip offset equals previous offset+duration.
      check('FCPXML timeline contiguous', _contiguous(xml));
    } catch (e) {
      check('FCPXML built + well-formed', false, '$e');
    }
  }

  // 6) SRT builder (synthetic words — whisper.cpp not installed).
  final srt = SrtBuilder(const [
    TranscriptWord(text: 'hello', start: 0.0, end: 0.4),
    TranscriptWord(text: 'world', start: 0.4, end: 0.9),
  ]).build();
  File('${outDir.path}/verify_words.srt').writeAsStringSync(srt);
  check('SRT one block per word',
      srt.contains('1\n00:00:00,000 --> 00:00:00,400\nhello') &&
          srt.contains('2\n'));

  stdout.writeln('\n${failures == 0 ? "ALL CHECKS PASSED" : "$failures CHECK(S) FAILED"}');
  exit(failures == 0 ? 0 : 1);
}

/// Verifies each <video> offset == running sum of prior durations.
bool _contiguous(String xml) {
  final re = RegExp(r'offset="(\d+)/60s" duration="(\d+)/60s"');
  var expected = 0;
  for (final m in re.allMatches(xml)) {
    final offset = int.parse(m.group(1)!);
    final dur = int.parse(m.group(2)!);
    if (offset != expected) return false;
    expected += dur;
  }
  return expected > 0;
}
