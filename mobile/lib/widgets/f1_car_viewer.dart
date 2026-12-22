import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

/// Visor 3D interactivo completamente offline para `assets/models/car.glb`.
/// Si el archivo falta o no puede cargarse, muestra un respaldo estático para
/// que el usuario pueda seguir registrando vueltas sin interrupciones.
class F1CarViewer extends StatefulWidget {
  const F1CarViewer({
    super.key,
    this.assetPath = 'assets/models/car.glb',
    this.label = '3D · Arrastra para rotar · Offline',
    this.teamColor = const Color(0xFFE10600),
    this.badgeText,
  });

  final String assetPath;
  final String label;
  final Color teamColor;
  final String? badgeText;

  @override
  State<F1CarViewer> createState() => _F1CarViewerState();
}

class _F1CarViewerState extends State<F1CarViewer> {
  late Future<bool> _assetExists;

  @override
  void initState() {
    super.initState();
    _assetExists = _checkAsset(widget.assetPath);
  }

  @override
  void didUpdateWidget(covariant F1CarViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.assetPath != widget.assetPath) {
      _assetExists = _checkAsset(widget.assetPath);
    }
  }

  Future<bool> _checkAsset(String path) async {
    try {
      await rootBundle.load(path);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        height: 235,
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, 0.25),
            radius: 0.95,
            colors: [
              widget.teamColor.withValues(alpha: 0.22),
              const Color(0xFF1A202E),
              const Color(0xFF0E121A),
            ],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: widget.teamColor.withValues(alpha: 0.4),
            width: 1.2,
          ),
        ),
        child: FutureBuilder<bool>(
          future: _assetExists,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.data != true) {
              return _StaticFallbackCar(color: widget.teamColor);
            }
            return Stack(
              fit: StackFit.expand,
              children: [
                // Sutil reflejo de pista debajo del auto.
                Positioned(
                  left: 28,
                  right: 28,
                  bottom: 24,
                  height: 18,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(99),
                      boxShadow: [
                        BoxShadow(
                          color: widget.teamColor.withValues(alpha: 0.35),
                          blurRadius: 28,
                          spreadRadius: 4,
                        ),
                      ],
                    ),
                  ),
                ),
                ModelViewer(
                  src: widget.assetPath,
                  alt: 'Auto de Fórmula 1 3D',
                  ar: false,
                  autoRotate: true,
                  autoRotateDelay: 800,
                  cameraControls: true,
                  disableZoom: false,
                  backgroundColor: Colors.transparent,
                  shadowIntensity: 1.2,
                  exposure: 1.15,
                  cameraOrbit: '42deg 68deg 6.3m',
                  minCameraOrbit: 'auto auto 4.0m',
                  maxCameraOrbit: 'auto 88deg 12m',
                ),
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
                          color: widget.teamColor.withValues(alpha: 0.9),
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
            );
          },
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
