import 'package:flutter/material.dart';

/// Draws downsampled absolute peaks (0..1) as a centered waveform.
class WaveformView extends StatelessWidget {
  const WaveformView({super.key, required this.peaks});

  final List<double> peaks;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 90,
      width: double.infinity,
      child: CustomPaint(
        painter: _WaveformPainter(
          peaks: peaks,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({required this.peaks, required this.color});

  final List<double> peaks;
  final Color color;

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
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter old) =>
      old.peaks != peaks || old.color != color;
}
