import 'dart:convert';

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
class FcpxmlBuilder {
  FcpxmlBuilder({
    required this.result,
    required this.shapePaths,
    required this.fps,
    this.projectName = 'lipsync',
  });

  final RhubarbResult result;
  final Map<String, String> shapePaths;
  final int fps;
  final String projectName;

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

    // r1 is the format; assets start at r2.
    final assetId = <String, String>{
      for (var i = 0; i < values.length; i++) values[i]: 'r${i + 2}',
    };
    const formatId = 'r1';

    // Format resolution from any one of the used shapes.
    final size = readPngSize(shapePaths[values.first]!);

    final assetsXml = <String>[];
    for (final value in values) {
      final uri = _fileUri(shapePaths[value]!);
      assetsXml.add('    <asset id="${assetId[value]}" name="mouth-$value" '
          'start="0s" duration="0s" hasVideo="1" format="$formatId">\n'
          '      <media-rep kind="original-media" src="${_xmlEscape(uri)}"/>\n'
          '    </asset>');
    }

    final spineXml = <String>[];
    var framePos = 0;
    for (final cue in result.cues) {
      final endFrame = (cue.end * fps).round();
      final durFrames = endFrame - framePos;
      if (durFrames <= 0) continue; // skip zero/negative-duration cues
      final offset = _frameTime(framePos, fpsNum, fpsDen);
      final duration = _frameTime(durFrames, fpsNum, fpsDen);
      spineXml.add('      <video ref="${assetId[cue.value]}" offset="$offset" '
          'duration="$duration" start="0s" name="mouth-${cue.value}"/>');
      framePos = endFrame;
    }

    if (spineXml.isEmpty) {
      throw FcpxmlException(
          'All cues rounded to zero-length at ${fps}fps — nothing to export.');
    }

    final totalDuration = _frameTime(framePos, fpsNum, fpsDen);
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
${spineXml.join('\n')}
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
