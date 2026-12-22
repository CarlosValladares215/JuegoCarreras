import 'dart:io';

import 'package:flutter/services.dart';

/// Servidor HTTP local (127.0.0.1) para servir Three.js, GLTFLoader, `race_3d.html`,
/// `showroom.html` y `car.glb` desde assets locales (funciona 100% en modo avión).
class LocalAssetServer {
  HttpServer? _server;

  int get port => _server?.port ?? 0;

  Future<void> _ensureStarted() async {
    if (_server != null) return;
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen(_handleRequest);
  }

  Future<Uri> startRace({
    required String trackId,
    required String driverId,
    required int laps,
    required int level,
    required double botScale,
  }) async {
    await _ensureStarted();
    return Uri.http(
      '127.0.0.1:${_server!.port}',
      '/race_3d.html',
      {
        'track': trackId,
        'driver': driverId,
        'laps': '$laps',
        'level': '$level',
        'botScale': botScale.toStringAsFixed(2),
      },
    );
  }

  Future<Uri> startShowroom({
    required String colorHex,
    required String accentHex,
  }) async {
    await _ensureStarted();
    return Uri.http(
      '127.0.0.1:${_server!.port}',
      '/showroom.html',
      {'color': colorHex, 'accent': accentHex},
    );
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final path = request.uri.path;
    final assetPath = switch (path) {
      '/' || '/race_3d.html' => 'assets/web/race_3d.html',
      '/showroom.html' => 'assets/web/showroom.html',
      '/three.module.min.js' => 'assets/web/three.module.min.js',
      '/GLTFLoader.js' => 'assets/web/GLTFLoader.js',
      '/BufferGeometryUtils.js' => 'assets/web/BufferGeometryUtils.js',
      '/car.glb' => 'assets/models/car.glb',
      _ => null,
    };

    if (assetPath == null) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }

    try {
      final data = await rootBundle.load(assetPath);
      final bytes =
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      request.response.headers.contentType = _contentTypeFor(assetPath);
      request.response.headers.set('Cache-Control', 'no-store');
      request.response.add(bytes);
    } catch (_) {
      request.response.statusCode = HttpStatus.notFound;
    } finally {
      await request.response.close();
    }
  }

  ContentType _contentTypeFor(String path) {
    if (path.endsWith('.html')) return ContentType.html;
    if (path.endsWith('.js')) {
      return ContentType('application', 'javascript', charset: 'utf-8');
    }
    if (path.endsWith('.glb')) return ContentType('model', 'gltf-binary');
    return ContentType.binary;
  }

  Future<void> close() async {
    await _server?.close(force: true);
    _server = null;
  }
}
