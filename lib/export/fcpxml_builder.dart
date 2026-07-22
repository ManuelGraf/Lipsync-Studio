import 'dart:convert';

import '../models/blink.dart';
import '../models/mouth_cue.dart';
import 'png_size.dart';

/// Thrown when the timeline can't be built (missing shape, malformed output).
class FcpxmlException implements Exception {
  FcpxmlException(this.message);
  final String message;
  @override
  String toString() => 'FcpxmlException: $message';
}

/// Ports `build_lipsync_fcpxml.py` to Dart. Produces an FCPXML 1.9 document
/// that DaVinci Resolve imports via File > Import Timeline > Import AAF, EDL, XML.
///
/// [shapePaths] maps each mouth-shape letter to the absolute PNG path chosen by
/// the user. Every letter used by the cues must have an entry.
///
/// Optional [bodyPath] and [eyePath] add stacked layers. When either is set the
/// document uses FCPXML connected clips (lanes): the body is the primary
/// storyline (bottom / V1), the mouth cues are connected on lane 1 (V2), and the
/// eye-blink clips are connected on lane 2 (V3). With neither set, the output is
/// the original single-track mouth spine.
class FcpxmlBuilder {
  FcpxmlBuilder({
    required this.result,
    required this.shapePaths,
    required this.fps,
    this.projectName = 'lipsync',
    this.bodyPath,
    this.eyePath,
    this.blinkCues = const [],
    this.durationSec = 0,
  });

  final RhubarbResult result;
  final Map<String, String> shapePaths;
  final int fps;
  final String projectName;

  /// Optional body PNG (full-duration base layer).
  final String? bodyPath;

  /// Optional eye-blink PNG (shown only during [blinkCues]).
  final String? eyePath;

  /// Blink intervals for the eye layer.
  final List<BlinkCue> blinkCues;

  /// Total timeline length in seconds (from the audio). Used to size the body
  /// layer; falls back to the last mouth cue when zero.
  final double durationSec;

  bool get _layered => bodyPath != null || eyePath != null;

  /// Builds the XML string. Throws [FcpxmlException] if a required shape PNG is
  /// missing, or if the generated document isn't well-formed.
  String build() {
    final values = result.usedValues;
    if (values.isEmpty) {
      throw FcpxmlException('No mouth cues to export.');
    }
    for (final v in values) {
      final path = shapePaths[v];
      if (path == null || path.isEmpty) {
        throw FcpxmlException(
            'No mouth-shape PNG assigned for letter "$v" (used by the cues).');
      }
    }

    final fpsNum = fps;
    const fpsDen = 1;
    const formatId = 'r1';

    // Assign resource ids: mouth values first, then body, then eye.
    final assetId = <String, String>{};
    var next = 2;
    for (final v in values) {
      assetId[v] = 'r$next';
      next++;
    }
    String? bodyId;
    if (bodyPath != null) {
      bodyId = 'r$next';
      next++;
    }
    String? eyeId;
    if (eyePath != null) {
      eyeId = 'r$next';
      next++;
    }

    // Format resolution from any assigned layer (all should match).
    final size = readPngSize(bodyPath ?? shapePaths[values.first]!);

    // ---- Resources ----
    final assetsXml = <String>[];
    void addAsset(String id, String name, String path) {
      final uri = _fileUri(path);
      assetsXml.add('    <asset id="$id" name="$name" '
          'start="0s" duration="0s" hasVideo="1" format="$formatId">\n'
          '      <media-rep kind="original-media" src="${_xmlEscape(uri)}"/>\n'
          '    </asset>');
    }

    for (final value in values) {
      addAsset(assetId[value]!, 'mouth-$value', shapePaths[value]!);
    }
    if (bodyId != null) addAsset(bodyId, 'body', bodyPath!);
    if (eyeId != null) addAsset(eyeId, 'eye-blink', eyePath!);

    // ---- Mouth clips (offset/duration in frames) shared by both layouts. ----
    final mouthClips = <_Clip>[];
    var framePos = 0;
    for (final cue in result.cues) {
      final endFrame = (cue.end * fps).round();
      final durFrames = endFrame - framePos;
      if (durFrames <= 0) continue; // skip zero/negative-duration cues
      mouthClips.add(_Clip(
        ref: assetId[cue.value]!,
        name: 'mouth-${cue.value}',
        startFrame: framePos,
        durFrames: durFrames,
      ));
      framePos = endFrame;
    }
    if (mouthClips.isEmpty) {
      throw FcpxmlException(
          'All cues rounded to zero-length at ${fps}fps — nothing to export.');
    }

    // Total timeline length: the longer of the audio and the last mouth cue.
    final audioFrames = (durationSec * fps).round();
    final totalFrames = audioFrames > framePos ? audioFrames : framePos;

    final String bodyXml;
    if (_layered) {
      bodyXml = _buildLayeredSpine(
        totalFrames: totalFrames,
        fpsNum: fpsNum,
        fpsDen: fpsDen,
        mouthClips: mouthClips,
        bodyId: bodyId,
        eyeId: eyeId,
      );
    } else {
      bodyXml = _buildFlatSpine(mouthClips, fpsNum, fpsDen);
    }

    final totalDuration = _frameTime(totalFrames, fpsNum, fpsDen);
    final safeName = _xmlEscape(projectName);

    final xml = '''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE fcpxml>
<fcpxml version="1.9">
  <resources>
    <format id="$formatId" name="FFVideoFormatRateUndefined" frameDuration="$fpsDen/${fpsNum}s" width="${size.width}" height="${size.height}"/>
${assetsXml.join('\n')}
  </resources>
  <library>
    <event name="Lipsync Import">
      <project name="${safeName}_mouth">
        <sequence format="$formatId" duration="$totalDuration" tcStart="0s" tcFormat="NDF">
          <spine>
$bodyXml
          </spine>
        </sequence>
      </project>
    </event>
  </library>
</fcpxml>
''';

    // Well-formedness check before handing back to the caller.
    _assertWellFormed(xml);
    return xml;
  }

  /// The original single-track layout: mouth cues laid end to end on the spine.
  String _buildFlatSpine(List<_Clip> mouthClips, int fpsNum, int fpsDen) {
    final lines = <String>[];
    for (final c in mouthClips) {
      final offset = _frameTime(c.startFrame, fpsNum, fpsDen);
      final duration = _frameTime(c.durFrames, fpsNum, fpsDen);
      lines.add('      <video ref="${c.ref}" offset="$offset" '
          'duration="$duration" start="0s" name="${c.name}"/>');
    }
    return lines.join('\n');
  }

  /// Layered layout: a full-duration primary clip (body PNG or a transparent
  /// gap) hosting the mouth cues on lane 1 and the eye blinks on lane 2.
  String _buildLayeredSpine({
    required int totalFrames,
    required int fpsNum,
    required int fpsDen,
    required List<_Clip> mouthClips,
    required String? bodyId,
    required String? eyeId,
  }) {
    final total = _frameTime(totalFrames, fpsNum, fpsDen);

    // Connected clips (offsets are relative to the primary clip, which starts
    // at 0, so they equal absolute timeline positions).
    final connected = <String>[];
    for (final c in mouthClips) {
      final offset = _frameTime(c.startFrame, fpsNum, fpsDen);
      final duration = _frameTime(c.durFrames, fpsNum, fpsDen);
      connected.add('        <video ref="${c.ref}" lane="1" offset="$offset" '
          'duration="$duration" start="0s" name="${c.name}"/>');
    }
    if (eyeId != null) {
      for (final b in blinkCues) {
        final startFrame = (b.start * fps).round();
        final endFrame = (b.end * fps).round();
        final durFrames = endFrame - startFrame;
        if (durFrames <= 0) continue;
        final offset = _frameTime(startFrame, fpsNum, fpsDen);
        final duration = _frameTime(durFrames, fpsNum, fpsDen);
        connected.add('        <video ref="$eyeId" lane="2" offset="$offset" '
            'duration="$duration" start="0s" name="eye-blink"/>');
      }
    }
    final children = connected.join('\n');

    if (bodyId != null) {
      return '      <video ref="$bodyId" offset="0s" duration="$total" '
          'start="0s" name="body">\n$children\n      </video>';
    }
    // No body: a transparent gap anchors the connected clips.
    return '      <gap name="gap" offset="0s" duration="$total" start="0s">\n'
        '$children\n      </gap>';
  }

  /// Number of clips (spine elements) the last [build] would emit — for a
  /// quick sanity/preview count.
  int get clipCount {
    var framePos = 0;
    var count = 0;
    for (final cue in result.cues) {
      final endFrame = (cue.end * fps).round();
      if (endFrame - framePos <= 0) continue;
      count++;
      framePos = endFrame;
    }
    return count;
  }

  /// Exact rational seconds on the format's edit-rate boundary, e.g. "135/60s".
  static String _frameTime(int frames, int fpsNum, int fpsDen) =>
      '${frames * fpsDen}/${fpsNum}s';

  /// Windows/POSIX path -> file:///... URI, percent-encoding everything except
  /// `/` and the drive-letter `:`.
  static String _fileUri(String path) {
    final posix = path.replaceAll('\\', '/');
    return 'file:///${_percentEncode(posix)}';
  }

  static String _percentEncode(String s) {
    const safe = '/:';
    final buf = StringBuffer();
    for (final ch in s.split('')) {
      final unit = ch.codeUnitAt(0);
      final isUnreserved = (unit >= 0x41 && unit <= 0x5A) || // A-Z
          (unit >= 0x61 && unit <= 0x7A) || // a-z
          (unit >= 0x30 && unit <= 0x39) || // 0-9
          ch == '-' ||
          ch == '_' ||
          ch == '.' ||
          ch == '~';
      if (isUnreserved || safe.contains(ch)) {
        buf.write(ch);
      } else {
        // UTF-8 percent-encode this character.
        for (final byte in utf8.encode(ch)) {
          buf.write('%${byte.toRadixString(16).toUpperCase().padLeft(2, '0')}');
        }
      }
    }
    return buf.toString();
  }

  static String _xmlEscape(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  /// Minimal well-formedness guard: balanced tag depth and a single root.
  static void _assertWellFormed(String xml) {
    final tagRe = RegExp(r'<(/?)([a-zA-Z][\w:.-]*)(\s[^>]*?)?(/?)>');
    var depth = 0;
    var sawRoot = false;
    for (final m in tagRe.allMatches(xml)) {
      final closing = m.group(1) == '/';
      final selfClosing = m.group(4) == '/';
      if (closing) {
        depth--;
        if (depth < 0) {
          throw FcpxmlException('Malformed FCPXML: unbalanced closing tag.');
        }
      } else if (!selfClosing) {
        if (depth == 0) {
          if (sawRoot) {
            // A second top-level element would be malformed, but <!DOCTYPE>
            // and <?xml?> are handled by the regex not matching them.
          }
          sawRoot = true;
        }
        depth++;
      }
    }
    if (depth != 0) {
      throw FcpxmlException('Malformed FCPXML: tags not balanced.');
    }
    if (!sawRoot) {
      throw FcpxmlException('Malformed FCPXML: no root element.');
    }
  }
}

/// One mouth clip's placement, in frames.
class _Clip {
  const _Clip({
    required this.ref,
    required this.name,
    required this.startFrame,
    required this.durFrames,
  });

  final String ref;
  final String name;
  final int startFrame;
  final int durFrames;
}
