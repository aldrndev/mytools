import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

import '../models/payroll_models.dart';
import '../models/pdf_models.dart';

final class _FfiByteResult extends ffi.Struct {
  external ffi.Pointer<ffi.Uint8> data;

  @ffi.Size()
  external int len;

  @ffi.Size()
  external int cap;

  external ffi.Pointer<Utf8> error;
}

final class _FfiStringResult extends ffi.Struct {
  external ffi.Pointer<Utf8> json;
  external ffi.Pointer<Utf8> error;
}

typedef _ExtractNative = _FfiStringResult Function(
  ffi.Pointer<ffi.Uint8> pdfPtr,
  ffi.Size pdfLen,
  ffi.Pointer<Utf8> passwordPtr,
);
typedef _ExtractDart = _FfiStringResult Function(
  ffi.Pointer<ffi.Uint8> pdfPtr,
  int pdfLen,
  ffi.Pointer<Utf8> passwordPtr,
);

typedef _EditNative = _FfiByteResult Function(
  ffi.Pointer<ffi.Uint8> pdfPtr,
  ffi.Size pdfLen,
  ffi.Pointer<Utf8> editsJsonPtr,
  ffi.Pointer<Utf8> passwordPtr,
);
typedef _EditDart = _FfiByteResult Function(
  ffi.Pointer<ffi.Uint8> pdfPtr,
  int pdfLen,
  ffi.Pointer<Utf8> editsJsonPtr,
  ffi.Pointer<Utf8> passwordPtr,
);

typedef _CalcPayrollNative = _FfiStringResult Function(
  ffi.Pointer<Utf8> inputJsonPtr,
);
typedef _CalcPayrollDart = _FfiStringResult Function(
  ffi.Pointer<Utf8> inputJsonPtr,
);

typedef _FreeByteNative = ffi.Void Function(_FfiByteResult res);
typedef _FreeByteDart = void Function(_FfiByteResult res);

typedef _FreeStringNative = ffi.Void Function(_FfiStringResult res);
typedef _FreeStringDart = void Function(_FfiStringResult res);

class RustPdfCoreException implements Exception {
  const RustPdfCoreException(this.message, {this.isPasswordError = false});

  final String message;
  final bool isPasswordError;

  @override
  String toString() => message;
}

/// Direct C-ABI FFI bridge to `packages/rust-core` (`libpdf_editor_core`).
class RustCoreBridge {
  RustCoreBridge._(ffi.DynamicLibrary dylib)
      : _extractDoc = dylib
            .lookupFunction<_ExtractNative, _ExtractDart>('pdf_core_extract_document'),
        _editBytes = dylib
            .lookupFunction<_EditNative, _EditDart>('pdf_core_edit_bytes'),
        _calcPayroll = dylib.lookupFunction<_CalcPayrollNative, _CalcPayrollDart>(
          'pdf_core_calculate_payroll',
        ),
        _freeByteResult = dylib
            .lookupFunction<_FreeByteNative, _FreeByteDart>('pdf_core_free_byte_result'),
        _freeStringResult = dylib.lookupFunction<_FreeStringNative, _FreeStringDart>(
          'pdf_core_free_string_result',
        );

  static RustCoreBridge? _instance;
  static String? _overrideDylibPath;

  final _ExtractDart _extractDoc;
  final _EditDart _editBytes;
  final _CalcPayrollDart _calcPayroll;
  final _FreeByteDart _freeByteResult;
  final _FreeStringDart _freeStringResult;

  static void configureOverridePath(String path) {
    _overrideDylibPath = path;
    _instance = null;
  }

  static RustCoreBridge get instance {
    return _instance ??= RustCoreBridge._(_openLibrary());
  }

  static ffi.DynamicLibrary _openLibrary() {
    if (_overrideDylibPath != null) {
      return ffi.DynamicLibrary.open(_overrideDylibPath!);
    }

    if (Platform.isIOS) {
      return ffi.DynamicLibrary.process();
    }

    if (Platform.isAndroid) {
      return ffi.DynamicLibrary.open('libpdf_editor_core.so');
    }

    if (Platform.isMacOS) {
      // 1. Check inside macOS .app bundle Frameworks directory
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      final bundledPath = p.normalize(
        p.join(exeDir, '..', 'Frameworks', 'libpdf_editor_core.dylib'),
      );
      if (File(bundledPath).existsSync()) {
        return ffi.DynamicLibrary.open(bundledPath);
      }

      // 2. Fallback for `flutter test` & local development inside monorepo
      final cwd = Directory.current.path;
      final candidates = [
        p.join(cwd, '..', '..', 'packages', 'rust-core', 'target', 'release', 'libpdf_editor_core.dylib'),
        p.join(cwd, '..', '..', 'packages', 'rust-core', 'target', 'debug', 'libpdf_editor_core.dylib'),
        p.join(cwd, 'packages', 'rust-core', 'target', 'release', 'libpdf_editor_core.dylib'),
      ];
      for (final candidate in candidates) {
        final normalized = p.normalize(candidate);
        if (File(normalized).existsSync()) {
          return ffi.DynamicLibrary.open(normalized);
        }
      }

      return ffi.DynamicLibrary.open('libpdf_editor_core.dylib');
    }

    throw UnsupportedError('Unsupported platform: ${Platform.operatingSystem}');
  }

  /// Synchronous payroll calculation via native Rust engine (< 0.05ms).
  PayrollCalculationResult calculatePayrollSync({
    required Earnings earnings,
    required DeductionsConfig deductionsConfig,
    required PtkpStatus ptkpStatus,
  }) {
    final payload = jsonEncode({
      'earnings': earnings.toJson(),
      'deductionsConfig': deductionsConfig.toJson(),
      'ptkpStatus': ptkpStatus.code,
    });

    final inputPtr = payload.toNativeUtf8();
    try {
      final res = _calcPayroll(inputPtr);
      try {
        if (res.error != ffi.nullptr) {
          throw RustPdfCoreException(res.error.toDartString());
        }
        final jsonStr = res.json.toDartString();
        final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
        return PayrollCalculationResult.fromJson(decoded);
      } finally {
        _freeStringResult(res);
      }
    } finally {
      calloc.free(inputPtr);
    }
  }

  ExtractedPdfDocumentModel extractDocumentSync(
    Uint8List pdfBytes, {
    String? password,
  }) {
    final pdfPtr = calloc<ffi.Uint8>(pdfBytes.length);
    pdfPtr.asTypedList(pdfBytes.length).setAll(0, pdfBytes);
    final pwPtr = (password != null && password.isNotEmpty)
        ? password.toNativeUtf8()
        : ffi.nullptr;

    try {
      final res = _extractDoc(pdfPtr, pdfBytes.length, pwPtr);
      try {
        if (res.error != ffi.nullptr) {
          final msg = res.error.toDartString();
          throw RustPdfCoreException(
            msg,
            isPasswordError: msg.toLowerCase().contains('password') ||
                msg.toLowerCase().contains('decrypt') ||
                msg.toLowerCase().contains('invalid pdf'),
          );
        }
        final decoded =
            jsonDecode(res.json.toDartString()) as Map<String, dynamic>;
        return ExtractedPdfDocumentModel.fromJson(decoded);
      } finally {
        _freeStringResult(res);
      }
    } finally {
      calloc.free(pdfPtr);
      if (pwPtr != ffi.nullptr) {
        calloc.free(pwPtr);
      }
    }
  }

  Uint8List editPdfBytesSync(
    Uint8List pdfBytes, {
    required List<Map<String, dynamic>> editsJsonList,
    String? password,
  }) {
    final pdfPtr = calloc<ffi.Uint8>(pdfBytes.length);
    pdfPtr.asTypedList(pdfBytes.length).setAll(0, pdfBytes);
    final editsPtr = jsonEncode(editsJsonList).toNativeUtf8();
    final pwPtr = (password != null && password.isNotEmpty)
        ? password.toNativeUtf8()
        : ffi.nullptr;

    try {
      final res = _editBytes(pdfPtr, pdfBytes.length, editsPtr, pwPtr);
      try {
        if (res.error != ffi.nullptr) {
          final msg = res.error.toDartString();
          throw RustPdfCoreException(
            msg,
            isPasswordError: msg.toLowerCase().contains('password'),
          );
        }
        return Uint8List.fromList(res.data.asTypedList(res.len));
      } finally {
        _freeByteResult(res);
      }
    } finally {
      calloc.free(pdfPtr);
      calloc.free(editsPtr);
      if (pwPtr != ffi.nullptr) {
        calloc.free(pwPtr);
      }
    }
  }

  /// Extracts editable PDF operators & coordinates on a background Dart Isolate.
  static Future<ExtractedPdfDocumentModel> extractDocumentAsync(
    Uint8List pdfBytes, {
    String? password,
  }) {
    final overridePath = _overrideDylibPath;
    return Isolate.run(() {
      if (overridePath != null) {
        RustCoreBridge.configureOverridePath(overridePath);
      }
      return RustCoreBridge.instance.extractDocumentSync(
        pdfBytes,
        password: password,
      );
    });
  }

  /// Applies content-stream PDF edits on a background Dart Isolate so UI stays at 120fps.
  static Future<Uint8List> editPdfBytesAsync(
    Uint8List pdfBytes, {
    required List<EditablePdfTextItem> modifiedItems,
    String? password,
  }) {
    final overridePath = _overrideDylibPath;
    final serializedEdits =
        modifiedItems.map((e) => e.toEditOperationJson()).toList();
    return Isolate.run(() {
      if (overridePath != null) {
        RustCoreBridge.configureOverridePath(overridePath);
      }
      return RustCoreBridge.instance.editPdfBytesSync(
        pdfBytes,
        editsJsonList: serializedEdits,
        password: password,
      );
    });
  }
}
