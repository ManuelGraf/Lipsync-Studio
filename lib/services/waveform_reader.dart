import 'dart:io';
import 'dart:typed_data';

/// Reads a mono 16-bit PCM WAV and downsamples it to [peakCount] absolute
/// peak values in 0..1, for drawing with a CustomPainter. Small WAVs only —
/// the whole file is read into memory.
List<double> readWaveformPeaks(String wavPath, {int peakCount = 800}) {
  final bytes = File(wavPath).readAsBytesSync();
  final data = ByteData.sublistView(Uint8List.fromList(bytes));

  // Walk RIFF chunks to find "data" and the format's bits/channels.
  if (bytes.length < 12) return List.filled(peakCount, 0);
  // "RIFF"...."WAVE"
  int pos = 12;
  int dataOffset = -1;
  int dataLength = 0;
  int bitsPerSample = 16;
  int channels = 1;

  while (pos + 8 <= bytes.length) {
    final chunkId = String.fromCharCodes(bytes.sublist(pos, pos + 4));
    final chunkSize = data.getUint32(pos + 4, Endian.little);
    final body = pos + 8;
    if (chunkId == 'fmt ') {
      channels = data.getUint16(body + 2, Endian.little);
      bitsPerSample = data.getUint16(body + 14, Endian.little);
    } else if (chunkId == 'data') {
      dataOffset = body;
      dataLength = chunkSize;
      break;
    }
    // Chunks are word-aligned (padded to even length).
    pos = body + chunkSize + (chunkSize.isOdd ? 1 : 0);
  }

  if (dataOffset < 0 || bitsPerSample != 16) {
    return List.filled(peakCount, 0);
  }

  final bytesPerSample = bitsPerSample ~/ 8;
  final frameStride = bytesPerSample * channels;
  final end = (dataOffset + dataLength).clamp(0, bytes.length);
  final totalFrames = ((end - dataOffset) ~/ frameStride);
  if (totalFrames <= 0) return List.filled(peakCount, 0);

  final peaks = List<double>.filled(peakCount, 0);
  final framesPerPeak = (totalFrames / peakCount).ceil().clamp(1, totalFrames);

  for (var pk = 0; pk < peakCount; pk++) {
    final startFrame = pk * framesPerPeak;
    if (startFrame >= totalFrames) break;
    final stopFrame =
        (startFrame + framesPerPeak).clamp(0, totalFrames);
    var maxAbs = 0;
    for (var f = startFrame; f < stopFrame; f++) {
      // Use channel 0.
      final sampleIndex = dataOffset + f * frameStride;
      if (sampleIndex + 1 >= end) break;
      final s = data.getInt16(sampleIndex, Endian.little).abs();
      if (s > maxAbs) maxAbs = s;
    }
    peaks[pk] = maxAbs / 32768.0;
  }

  return peaks;
}
