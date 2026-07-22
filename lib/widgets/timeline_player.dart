import 'package:flutter/material.dart';

import '../app_state.dart';
import '../services/playback_controller.dart';
import 'waveform_view.dart';

/// Transport for the loaded clip: play/pause, a time readout, and the waveform
/// rendered as a scrubbable timeline (click to seek). Synced to the same
/// playhead that drives the character preview.
class TimelinePlayer extends StatelessWidget {
  const TimelinePlayer({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state.playback,
      builder: (context, _) {
        final peaks = state.waveformPeaks;
        final playback = state.playback;
        final hasClip = peaks != null && playback.hasSource;

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            border: Border.all(color: Theme.of(context).dividerColor),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              IconButton(
                iconSize: 36,
                tooltip: playback.isPlaying ? 'Pause' : 'Play',
                icon: Icon(playback.isPlaying
                    ? Icons.pause_circle
                    : Icons.play_circle),
                color: Theme.of(context).colorScheme.primary,
                onPressed: hasClip ? playback.toggle : null,
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 96,
                child: Text(
                  '${_fmt(playback.position)} / ${_fmt(playback.duration)}',
                  style: const TextStyle(
                      fontFeatures: [FontFeature.tabularFigures()],
                      fontSize: 12),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: hasClip
                    ? _scrubBar(context, peaks, playback)
                    : const SizedBox(
                        height: 72,
                        child: Center(
                          child: Text('Load a file to see the timeline.',
                              style: TextStyle(color: Colors.grey)),
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _scrubBar(
      BuildContext context, List<double> peaks, PlaybackController playback) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _seekTo(playback, d.localPosition.dx, width),
          onHorizontalDragUpdate: (d) =>
              _seekTo(playback, d.localPosition.dx, width),
          child: WaveformView(
            peaks: peaks,
            height: 72,
            playheadFraction: playback.fraction,
          ),
        );
      },
    );
  }

  void _seekTo(PlaybackController playback, double dx, double width) {
    if (width <= 0 || playback.duration <= 0) return;
    final frac = (dx / width).clamp(0.0, 1.0);
    playback.seek(frac * playback.duration);
  }

  /// mm:ss.cs
  static String _fmt(double seconds) {
    if (seconds.isNaN || seconds < 0) seconds = 0;
    final total = seconds;
    final m = (total ~/ 60).toString().padLeft(2, '0');
    final s = (total % 60).floor().toString().padLeft(2, '0');
    final cs = (((total - total.floor()) * 100).floor()).toString().padLeft(2, '0');
    return '$m:$s.$cs';
  }
}
