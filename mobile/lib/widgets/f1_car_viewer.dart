import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../game/local_asset_server.dart';

/// Visor 3D offline basado en Three.js (`showroom.html`) que muestra `car.glb`
/// sobre una plataforma limpia de estudio, pintado con el color real de tu equipo.
class F1CarViewer extends StatefulWidget {
  const F1CarViewer({
    super.key,
    this.assetPath = 'assets/models/car.glb',
    this.label = '3D · Arrastra para rotar · Offline',
    this.teamColor = const Color(0xFFE10600),
    this.accentColor = const Color(0xFFFFFFFF),
    this.badgeText,
  });

  final String assetPath;
  final String label;
  final Color teamColor;
  final Color accentColor;
  final String? badgeText;

  @override
  State<F1CarViewer> createState() => _F1CarViewerState();
}

class _F1CarViewerState extends State<F1CarViewer> {
  final LocalAssetServer _server = LocalAssetServer();
  WebViewController? _webController;
  bool _assetAvailable = true;
  bool _booted = false;

  String _toHex(Color c) {
    final rgb = c.toARGB32() & 0x00FFFFFF;
    return rgb.toRadixString(16).padLeft(6, '0');
  }

  @override
  void initState() {
    super.initState();
    _initViewer();
  }

  Future<void> _initViewer() async {
    try {
      await rootBundle.load(widget.assetPath);
    } catch (_) {
      if (mounted) setState(() => _assetAvailable = false);
      return;
    }

    try {
      final url = await _server.startShowroom(
        colorHex: _toHex(widget.teamColor),
        accentHex: _toHex(widget.accentColor),
      );
      final web = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0xFF141923))
        ..loadRequest(url);
      if (mounted) {
        setState(() {
          _webController = web;
          _booted = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _assetAvailable = false);
    }
  }

  @override
  void didUpdateWidget(covariant F1CarViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_booted &&
        (oldWidget.teamColor != widget.teamColor ||
            oldWidget.accentColor != widget.accentColor)) {
      final p = _toHex(widget.teamColor);
      final a = _toHex(widget.accentColor);
      _webController?.runJavaScript('window.setLivery?.("$p", "$a");');
    }
  }

  @override
  void dispose() {
    _server.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        height: 235,
        decoration: BoxDecoration(
          color: const Color(0xFF141923),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: widget.teamColor.withValues(alpha: 0.45),
            width: 1.2,
          ),
        ),
        child: !_assetAvailable
            ? _StaticFallbackCar(color: widget.teamColor)
            : Stack(
                fit: StackFit.expand,
                children: [
                  if (_webController != null)
                    WebViewWidget(
                      controller: _webController!,
                      // Evita que el ListView padre capture el arrastre al rotar el auto 3D.
                      gestureRecognizers: {
                        Factory<OneSequenceGestureRecognizer>(
                          () => EagerGestureRecognizer(),
                        ),
                      },
                    )
                  else
                    const Center(child: CircularProgressIndicator()),
                  if (widget.badgeText != null)
                    Positioned(
                      right: 12,
                      top: 10,
                      child: IgnorePointer(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: widget.teamColor.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            widget.badgeText!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 12,
                    bottom: 10,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          child: Text(
                            widget.label,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _StaticFallbackCar extends StatelessWidget {
  const _StaticFallbackCar({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.directions_car_filled, size: 72, color: color),
          const SizedBox(height: 8),
          const Text(
            'Vista 2D de respaldo (modelo 3D no disponible)',
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
