import 'dart:io';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models/blink.dart';

/// Live composite of the character at the transport's current playhead:
/// body (back) → active mouth shape → eye-blink PNG (front, only while a blink
/// is active). Same-size PNGs overlay exactly as they will in the export.
class CharacterPreview extends StatelessWidget {
  const CharacterPreview({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    // Rebuild on both asset/pipeline changes and playhead movement.
    return ListenableBuilder(
      listenable: Listenable.merge([state, state.playback]),
      builder: (context, _) => _content(context),
    );
  }

  Widget _content(BuildContext context) {
    final t = state.playback.position;
    final bodyPath = _nonEmpty(state.settings.bodyShapePath);
    final mouthLetter = state.rhubarbResult?.valueAt(t);
    final mouthPath = mouthLetter == null
        ? null
        : _nonEmpty(state.settings.shapePaths[mouthLetter]);
    final blinking = blinkActiveAt(state.blinkCues, t);
    final eyePath = blinking ? _nonEmpty(state.settings.eyeBlinkPath) : null;

    final anyAsset =
        bodyPath ?? mouthPath ?? _nonEmpty(state.settings.eyeBlinkPath);

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(12),
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
      ),
      clipBehavior: Clip.antiAlias,
      child: anyAsset == null
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Character preview\n\nDrop a body / mouth / eye PNG below to see it here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey),
                ),
              ),
            )
          : Stack(
              fit: StackFit.expand,
              children: [
                if (bodyPath != null) _layer(bodyPath),
                if (mouthPath != null) _layer(mouthPath),
                if (eyePath != null) _layer(eyePath),
              ],
            ),
    );
  }

  Widget _layer(String path) {
    final file = File(path);
    if (!file.existsSync()) return const SizedBox.shrink();
    // gaplessPlayback avoids a flash when the mouth image swaps per cue.
    return Image.file(file, fit: BoxFit.contain, gaplessPlayback: true);
  }

  String? _nonEmpty(String? s) => (s == null || s.isEmpty) ? null : s;
}
