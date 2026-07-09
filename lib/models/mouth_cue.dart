import 'dart:convert';

/// A single Rhubarb mouth-shape cue: [value] is one of A B C D E F G H X,
/// active from [start] to [end] seconds.
class MouthCue {
  const MouthCue({required this.start, required this.end, required this.value});

  final double start;
  final double end;
  final String value;

  factory MouthCue.fromJson(Map<String, dynamic> json) => MouthCue(
        start: (json['start'] as num).toDouble(),
        end: (json['end'] as num).toDouble(),
        value: json['value'] as String,
      );
}

/// Parsed Rhubarb output. Holds both the structured cues and the exact raw
/// JSON string Rhubarb emitted, so "Save lipsync JSON" writes the original
/// bytes rather than a re-serialized approximation.
class RhubarbResult {
  const RhubarbResult({required this.cues, required this.rawJson});

  final List<MouthCue> cues;
  final String rawJson;

  factory RhubarbResult.fromRawJson(String rawJson) {
    final data = jsonDecode(rawJson) as Map<String, dynamic>;
    final cues = (data['mouthCues'] as List<dynamic>)
        .map((e) => MouthCue.fromJson(e as Map<String, dynamic>))
        .toList();
    return RhubarbResult(cues: cues, rawJson: rawJson);
  }

  /// Distinct mouth-shape letters actually used, sorted.
  List<String> get usedValues =>
      cues.map((c) => c.value).toSet().toList()..sort();
}
