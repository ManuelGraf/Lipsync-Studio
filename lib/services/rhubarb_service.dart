import 'dart:io';

import '../models/mouth_cue.dart';
import 'ffmpeg_service.dart';

/// Wraps the Rhubarb Lip Sync CLI.
class RhubarbService {
  RhubarbService({required this.rhubarbPath});

  final String rhubarbPath;

  /// Runs Rhubarb on [wavPath] and returns the parsed result (cues + raw JSON).
  Future<RhubarbResult> run(String wavPath) async {
    final result = await Process.run(rhubarbPath, [
      '-f', 'json',
      '--machineReadable', // structured progress on stderr; JSON stays on stdout
      wavPath,
    ]);

    if (result.exitCode != 0) {
      throw MediaToolException('rhubarb failed:\n${result.stderr}');
    }

    final stdout = (result.stdout as String).trim();
    if (stdout.isEmpty) {
      throw MediaToolException('rhubarb produced no output.');
    }

    try {
      return RhubarbResult.fromRawJson(stdout);
    } catch (e) {
      throw MediaToolException('Could not parse rhubarb JSON: $e');
    }
  }
}
