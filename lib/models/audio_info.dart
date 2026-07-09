/// Audio-track attributes read from ffprobe.
class AudioInfo {
  const AudioInfo({
    required this.durationSeconds,
    required this.sampleRate,
    required this.channels,
    required this.codec,
    required this.bitRate,
  });

  final double durationSeconds;
  final int sampleRate;
  final int channels;
  final String codec;

  /// Bits per second, or null if ffprobe didn't report it.
  final int? bitRate;

  String get durationLabel {
    final total = durationSeconds.round();
    final m = (total ~/ 60).toString().padLeft(2, '0');
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s (${durationSeconds.toStringAsFixed(2)}s)';
  }

  String get bitRateLabel =>
      bitRate == null ? '—' : '${(bitRate! / 1000).round()} kbps';
}
