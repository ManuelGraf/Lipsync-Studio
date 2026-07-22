/// A single eye-blink interval: the blink PNG is shown from [start] to [end]
/// seconds; outside these intervals the eye layer is transparent.
class BlinkCue {
  const BlinkCue({required this.start, required this.end});

  final double start;
  final double end;

  bool contains(double t) => t >= start && t < end;
}

/// Generates evenly spaced eye blinks across a clip of [durationSec] seconds.
///
/// A blink of [blinkMs] milliseconds fires every [intervalMs] milliseconds.
/// Deterministic (no randomness) so the preview and the exported timeline match
/// exactly. The first blink starts one interval in, so the character doesn't
/// blink the instant the clip begins.
List<BlinkCue> generateBlinks(
  double durationSec, {
  int intervalMs = 4000,
  int blinkMs = 120,
}) {
  if (durationSec <= 0 || intervalMs <= 0 || blinkMs <= 0) return const [];
  final interval = intervalMs / 1000.0;
  final blink = blinkMs / 1000.0;
  final cues = <BlinkCue>[];
  for (var t = interval; t < durationSec; t += interval) {
    final end = (t + blink).clamp(0.0, durationSec);
    if (end <= t) continue;
    cues.add(BlinkCue(start: t, end: end));
  }
  return cues;
}

/// True if any blink in [cues] is active at time [t].
bool blinkActiveAt(List<BlinkCue> cues, double t) {
  for (final c in cues) {
    if (c.contains(t)) return true;
  }
  return false;
}
