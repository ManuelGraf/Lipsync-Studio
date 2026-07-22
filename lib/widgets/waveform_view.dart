import 'package:flutter/material.dart';

/// Draws downsampled absolute peaks (0..1) as a centered waveform, with an
/// optional playhead at [playheadFraction] (0..1 of the width).
class WaveformView extends StatelessWidget {
  const WaveformView({
    super.key,
    required this.peaks,
    this.playheadFraction,
    this.height = 90,
  });

  final List<double> peaks;

  /// 0..1 position of the playhead, or null to hide it.
  final double? playheadFraction;

  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _WaveformPainter(
          peaks: peaks,
          color: Theme.of(context).colorScheme.primary,
          playheadFraction: playheadFraction,
          playheadColor: Theme.of(context).colorScheme.error,
        ),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({
    required this.peaks,
    required this.color,
    required this.playheadColor,
    this.playheadFraction,
  });

  final List<double> peaks;
  final Color color;
  final Color playheadColor;
  final double? playheadFraction;

  @override
  void paint(Canvas canvas, Size size) {
    if (peaks.isEmpty) return;
    final mid = size.height / 2;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round;

    final n = peaks.length;
    for (var i = 0; i < n; i++) {
      final x = (i / n) * size.width;
      final h = peaks[i] * mid;
      canvas.drawLine(Offset(x, mid - h), Offset(x, mid + h), paint);
    }

    // Center line.
    final axis = Paint()
      ..color = color.withValues(alpha: 0.25)
      ..strokeWidth = 0.5;
    canvas.drawLine(Offset(0, mid), Offset(size.width, mid), axis);

    // Playhead.
    final f = playheadFraction;
    if (f != null) {
      final x = (f.clamp(0.0, 1.0)) * size.width;
      final head = Paint()
        ..color = playheadColor
        ..strokeWidth = 1.5;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), head);
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter old) =>
      old.peaks != peaks ||
      old.color != color ||
      old.playheadFraction != playheadFraction ||
      old.playheadColor != playheadColor;
}
