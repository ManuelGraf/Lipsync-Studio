import 'package:path/path.dart' as p;

/// The valid Rhubarb mouth-shape letters.
const List<String> kMouthLetters = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'X'];

/// A PNG assigned to a mouth-shape letter. Persisted as {letter, path}.
class MouthShape {
  MouthShape({required this.letter, required this.path});

  /// One of [kMouthLetters].
  String letter;

  /// Absolute path to the PNG on disk.
  String path;

  Map<String, dynamic> toJson() => {'letter': letter, 'path': path};

  factory MouthShape.fromJson(Map<String, dynamic> json) => MouthShape(
        letter: json['letter'] as String,
        path: json['path'] as String,
      );

  /// Auto-detect the letter from a filename matching `mouth-<letter>.png`
  /// (case-insensitive). Returns null if no match.
  static String? detectLetter(String filePath) {
    final name = p.basenameWithoutExtension(filePath).toLowerCase();
    final match = RegExp(r'^mouth-([a-hx])$').firstMatch(name);
    if (match == null) return null;
    return match.group(1)!.toUpperCase();
  }
}
