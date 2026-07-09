import 'dart:io';
import 'dart:typed_data';

class PngSize {
  const PngSize(this.width, this.height);
  final int width;
  final int height;
}

/// Reads a PNG's pixel dimensions from its IHDR chunk: big-endian uint32 at
/// byte offsets 16 (width) and 20 (height). No image library needed.
PngSize readPngSize(String path) {
  final bytes = File(path).readAsBytesSync();
  if (bytes.length < 24) {
    throw FormatException('File too small to be a PNG: $path');
  }
  // PNG signature check (first 8 bytes).
  const sig = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  for (var i = 0; i < 8; i++) {
    if (bytes[i] != sig[i]) {
      throw FormatException('Not a PNG file: $path');
    }
  }
  final data = ByteData.sublistView(Uint8List.fromList(bytes));
  final width = data.getUint32(16, Endian.big);
  final height = data.getUint32(20, Endian.big);
  return PngSize(width, height);
}
