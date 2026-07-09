import 'package:flutter_test/flutter_test.dart';

import 'package:lipsync_studio/export/srt_builder.dart';
import 'package:lipsync_studio/models/transcript_word.dart';
import 'package:lipsync_studio/models/mouth_cue.dart';
import 'package:lipsync_studio/export/fcpxml_builder.dart';

void main() {
  test('SRT builder emits one block per word with correct timestamps', () {
    final srt = SrtBuilder(const [
      TranscriptWord(text: 'hello', start: 0.0, end: 0.5),
      TranscriptWord(text: 'world', start: 0.5, end: 1.25),
    ]).build();

    expect(srt, contains('1\n00:00:00,000 --> 00:00:00,500\nhello'));
    expect(srt, contains('2\n00:00:00,500 --> 00:00:01,250\nworld'));
  });

  test('RhubarbResult parses cues and reports used values sorted', () {
    const raw =
        '{"metadata":{"duration":1.0},"mouthCues":[{"start":0,"end":0.5,"value":"B"},{"start":0.5,"end":1.0,"value":"A"}]}';
    final r = RhubarbResult.fromRawJson(raw);
    expect(r.cues.length, 2);
    expect(r.usedValues, ['A', 'B']);
  });

  test('FCPXML builder guards against missing mouth-shape PNGs', () {
    const raw =
        '{"mouthCues":[{"start":0,"end":0.5,"value":"A"},{"start":0.5,"end":1.0,"value":"B"}]}';
    final builder = FcpxmlBuilder(
      result: RhubarbResult.fromRawJson(raw),
      shapePaths: const {},
      fps: 60,
    );
    expect(() => builder.build(), throwsA(isA<FcpxmlException>()));
  });
}
