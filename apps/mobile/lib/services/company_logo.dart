import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

abstract final class CompanyLogo {
  static const maxFileBytes = 2 * 1024 * 1024;
  static const sizeError = 'Ukuran logo maksimal 2 MB.';
  static const _maxInputEdge = 4096;
  static const _maxOutputEdge = 640;

  static Future<String> encodeFile(Uint8List bytes) async {
    final png = await _normalize(bytes);
    return 'data:image/png;base64,${base64Encode(png)}';
  }

  static Uint8List? _embeddedBytes(String value) {
    var payload = value;
    if (value.startsWith('data:')) {
      final separator = value.indexOf(',');
      if (separator == -1) return null;
      final header = value.substring(0, separator);
      if (header != 'data:image/png;base64' &&
          header != 'data:image/jpeg;base64' &&
          header != 'data:image/jpg;base64') {
        return null;
      }
      payload = value.substring(separator + 1);
    }
    if (payload.isEmpty || payload.length > ((maxFileBytes + 2) ~/ 3) * 4) {
      return null;
    }
    try {
      final bytes = base64Decode(payload);
      return bytes.length <= maxFileBytes && _isSupported(bytes) ? bytes : null;
    } on FormatException {
      return null;
    }
  }

  static Future<Uint8List?> rasterBytes(String value) async {
    final bytes = _embeddedBytes(value);
    if (bytes == null) return null;
    try {
      return await _normalize(bytes);
    } on Exception {
      // A malformed logo from an older or imported record must not block its slip.
      return null;
    }
  }

  static bool _isSupported(Uint8List bytes) {
    if (bytes.length < 8) return false;
    const pngSignature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
    final isPng = pngSignature.indexed.every(
      (entry) => bytes[entry.$1] == entry.$2,
    );
    final isJpeg = bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF;
    return isPng || isJpeg;
  }

  static Future<Uint8List> _normalize(Uint8List bytes) async {
    if (bytes.length > maxFileBytes) throw const FormatException(sizeError);
    if (!_isSupported(bytes)) {
      throw const FormatException('Pilih gambar PNG atau JPG.');
    }

    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        final width = descriptor.width;
        final height = descriptor.height;
        if (width > _maxInputEdge || height > _maxInputEdge) {
          throw const FormatException(
            'Dimensi logo maksimal 4096 × 4096 piksel.',
          );
        }
        final codec = await descriptor.instantiateCodec(
          targetWidth: width >= height && width > _maxOutputEdge
              ? _maxOutputEdge
              : null,
          targetHeight: height > width && height > _maxOutputEdge
              ? _maxOutputEdge
              : null,
        );
        try {
          final frame = await codec.getNextFrame();
          try {
            final png = await frame.image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            if (png == null) {
              throw const FormatException('Logo tidak dapat dibaca.');
            }
            return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
          } finally {
            frame.image.dispose();
          }
        } finally {
          codec.dispose();
        }
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
  }
}
