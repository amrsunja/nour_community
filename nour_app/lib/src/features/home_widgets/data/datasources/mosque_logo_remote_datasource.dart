import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

final mosqueLogoRemoteDataProvider = Provider((ref) => MosqueLogoRemoteDatasource());

/// Mosque logo for the large prayer widget: widgets never use the network and
/// have little memory, so the app hands them a small PNG.
class MosqueLogoRemoteDatasource {
  static const _side = 100;
  static const _maxBytes = 8 * 1024 * 1024;

  final _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 20),
    responseType: ResponseType.bytes,
  ));

  Future<Uint8List> download(String url) async {
    final uri = Uri.parse(url);
    if (!uri.isScheme('https')) throw ArgumentError('logo: https only');
    final cancel = CancelToken();
    final res = await _dio.getUri<List<int>>(
      uri,
      cancelToken: cancel,
      onReceiveProgress: (received, _) {
        if (received > _maxBytes) cancel.cancel('logo too large');
      },
    );
    return _shrink(Uint8List.fromList(res.data ?? const []));
  }

  /// Decoded at its display size: the shorter side becomes [_side] pixels, the
  /// widget crops the rest to a circle.
  Future<Uint8List> _shrink(Uint8List bytes) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (width, height) {
        final scale = _side / (width < height ? width : height);
        if (scale >= 1) return ui.TargetImageSize(width: width, height: height);
        return ui.TargetImageSize(
          width: (width * scale).round().clamp(1, _side * 4),
          height: (height * scale).round().clamp(1, _side * 4),
        );
      },
    );
    try {
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      return data!.buffer.asUint8List();
    } finally {
      codec.dispose();
    }
  }
}
