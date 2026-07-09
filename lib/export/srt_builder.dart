import '../models/transcript_word.dart';

/// Builds a SubtitleEdit-style "burst on word" SRT: every word is its own
/// numbered subtitle block, using the word's own start/end timestamps.
class SrtBuilder {
  const SrtBuilder(this.words);

  final List<TranscriptWord> words;

  String build() {
    final buf = StringBuffer();
    var index = 1;
    for (final w in words) {
      final text = w.text.trim();
      if (text.isEmpty) continue;
      buf.writeln(index);
      buf.writeln('${_timestamp(w.start)} --> ${_timestamp(w.end)}');
      buf.writeln(text);
      buf.writeln();
      index++;
    }
    return buf.toString();
  }

  /// Number of subtitle blocks this would emit.
  int get blockCount => words.where((w) => w.text.trim().isNotEmpty).length;

  /// Seconds -> "HH:MM:SS,mmm".
  static String _timestamp(double seconds) {
    final clamped = seconds < 0 ? 0.0 : seconds;
    final totalMs = (clamped * 1000).round();
    final ms = totalMs % 1000;
    final totalSec = totalMs ~/ 1000;
    final s = totalSec % 60;
    final totalMin = totalSec ~/ 60;
    final m = totalMin % 60;
    final h = totalMin ~/ 60;
    String p2(int n) => n.toString().padLeft(2, '0');
    return '${p2(h)}:${p2(m)}:${p2(s)},${ms.toString().padLeft(3, '0')}';
  }
}
