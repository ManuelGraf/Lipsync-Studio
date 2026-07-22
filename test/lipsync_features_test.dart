import 'package:flutter_test/flutter_test.dart';

import 'package:lipsync_studio/export/fcpxml_builder.dart';
import 'package:lipsync_studio/models/blink.dart';
import 'package:lipsync_studio/models/mouth_cue.dart';

const _raw =
    '{"mouthCues":[{"start":0,"end":0.5,"value":"A"},{"start":0.5,"end":1.0,"value":"B"}]}';
const _shapes = {
  'A': 'test/fixtures/mouthA.png',
  'B': 'test/fixtures/mouthB.png',
};

void main() {
  group('generateBlinks', () {
    test('spaces blinks by the interval, first one interval in', () {
      final cues = generateBlinks(10, intervalMs: 4000, blinkMs: 120);
      expect(cues.map((c) => c.start), [4.0, 8.0]);
      expect(cues.first.end, closeTo(4.12, 1e-9));
    });

    test('empty for zero/invalid duration', () {
      expect(generateBlinks(0), isEmpty);
      expect(generateBlinks(-3), isEmpty);
    });

    test('blinkActiveAt reflects membership', () {
      final cues = generateBlinks(10, intervalMs: 4000, blinkMs: 120);
      expect(blinkActiveAt(cues, 4.05), isTrue);
      expect(blinkActiveAt(cues, 5.0), isFalse);
    });
  });

  group('MouthCue.valueAt', () {
    final r = RhubarbResult.fromRawJson(_raw);
    test('returns the active cue letter', () {
      expect(r.valueAt(0.1), 'A');
      expect(r.valueAt(0.7), 'B');
    });
    test('holds the last shape past the end', () {
      expect(r.valueAt(5.0), 'B');
    });
  });

  group('FcpxmlBuilder', () {
    test('flat single-track output when no body/eye assets', () {
      final xml = FcpxmlBuilder(
        result: RhubarbResult.fromRawJson(_raw),
        shapePaths: _shapes,
        fps: 60,
      ).build();
      expect(xml, isNot(contains('lane=')));
      expect(xml, isNot(contains('<gap')));
      expect(xml, contains('width="64" height="64"'));
    });

    test('layered output stacks body/mouth/eyes on lanes', () {
      final xml = FcpxmlBuilder(
        result: RhubarbResult.fromRawJson(_raw),
        shapePaths: _shapes,
        fps: 60,
        bodyPath: 'test/fixtures/body.png',
        eyePath: 'test/fixtures/eye.png',
        blinkCues: const [BlinkCue(start: 0.2, end: 0.3)],
        durationSec: 1.0,
      ).build();
      expect(xml, contains('name="body"'));
      expect(xml, contains('lane="1"')); // mouth
      expect(xml, contains('lane="2"')); // eye blink
      expect(xml, contains('name="eye-blink"'));
    });

    test('eye-only layered output uses a gap primary', () {
      final xml = FcpxmlBuilder(
        result: RhubarbResult.fromRawJson(_raw),
        shapePaths: _shapes,
        fps: 60,
        eyePath: 'test/fixtures/eye.png',
        blinkCues: const [BlinkCue(start: 0.2, end: 0.3)],
        durationSec: 1.0,
      ).build();
      expect(xml, contains('<gap'));
      expect(xml, contains('lane="2"'));
    });
  });
}
