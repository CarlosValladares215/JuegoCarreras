import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../audio/race_audio.dart';
import '../data/catalog.dart';
import '../game/local_asset_server.dart';
import '../logic/race_controller.dart';
import 'leaderboard_screen.dart';

/// Carrera 3D real en modo horizontal (landscape) usando el modelo `car.glb`
/// creado en Blender (clonado 12 veces con libreas distintas) y Three.js offline.
class RaceScreen extends StatefulWidget {
  const RaceScreen({
    super.key,
    required this.controller,
    required this.driverId,
    required this.trackId,
  });

  final RaceController controller;
  final String driverId;
  final String trackId;

  @override
  State<RaceScreen> createState() => _RaceScreenState();
}

class _RaceScreenState extends State<RaceScreen> {
  final LocalAssetServer _server = LocalAssetServer();
  final RaceAudio _audio = RaceAudio();

  WebViewController? _webController;
  String? _bootError;

  // Telemetría en vivo enviada desde el motor Three.js.
  int _kmh = 0;
  int _pos = 6;
  int _lapMs = 0;
  int _drsPct = 100;
  bool _offTrack = false;
  bool _autoGas = true;
  bool _ready = false;

  String _countdownLabel = '';
  Timer? _goHideTimer;

  bool _left = false;
  bool _right = false;
  bool _brake = false;
  bool _boost = false;

  bool _finished = false;
  int? _finishLapMs;
  int? _finishPos;
  int? _finishPts;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    _enterLandscape();
    _boot3D();
  }

  Future<void> _enterLandscape() async {
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  Future<void> _restorePortrait() async {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
  }

  Future<void> _boot3D() async {
    try {
      final url = await _server.start(
        trackId: widget.trackId,
        driverId: widget.driverId,
      );
      final web = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0xFF0E1118))
        ..addJavaScriptChannel(
          'RaceBridge',
          onMessageReceived: (message) => _onBridgeMessage(message.message),
        )
        ..loadRequest(url);

      if (mounted) setState(() => _webController = web);
    } catch (error) {
      if (mounted) setState(() => _bootError = '$error');
    }
  }

  void _onBridgeMessage(String msg) {
    if (!mounted) return;
    if (msg == 'ready') {
      setState(() => _ready = true);
      return;
    }
    if (msg.startsWith('cd:')) {
      final step = msg.substring(3);
      _audio.playCountdown();
      HapticFeedback.mediumImpact();
      setState(() => _countdownLabel = step);
      return;
    }
    if (msg == 'go') {
      _audio.playGo();
      HapticFeedback.heavyImpact();
      setState(() => _countdownLabel = '¡YA!');
      _goHideTimer?.cancel();
      _goHideTimer = Timer(const Duration(milliseconds: 900), () {
        if (mounted) setState(() => _countdownLabel = '');
      });
      return;
    }
    if (msg == 'boost') {
      _audio.playBoost();
      HapticFeedback.lightImpact();
      return;
    }
    if (msg == 'curb') {
      HapticFeedback.selectionClick();
      return;
    }
    if (msg.startsWith('hud:')) {
      final parts = msg.split(':');
      if (parts.length >= 6) {
        setState(() {
          _kmh = int.tryParse(parts[1]) ?? _kmh;
          _pos = int.tryParse(parts[2]) ?? _pos;
          _lapMs = int.tryParse(parts[3]) ?? _lapMs;
          _drsPct = int.tryParse(parts[4]) ?? _drsPct;
          _offTrack = parts[5] == '1';
        });
      }
      return;
    }
    if (msg.startsWith('finish:')) {
      final parts = msg.split(':');
      if (parts.length >= 4) {
        final ms = int.tryParse(parts[1]) ?? 65000;
        final pos = int.tryParse(parts[2]) ?? _pos;
        final pts = int.tryParse(parts[3]) ?? 0;
        _audio.playFinish();
        HapticFeedback.heavyImpact();
        setState(() {
          _finished = true;
          _finishLapMs = ms;
          _finishPos = pos;
          _finishPts = pts;
        });
        _persistLap(ms);
      }
    }
  }

  Future<void> _persistLap(int lapMs) async {
    try {
      await widget.controller.saveLap(
        driverId: widget.driverId,
        trackId: widget.trackId,
        lapMs: lapMs,
      );
    } catch (error) {
      if (mounted) setState(() => _saveError = '$error');
    }
  }

  void _sendInput(String key, bool value) {
    _webController?.runJavaScript('window.raceControls?.setInput("$key", $value);');
  }

  void _toggleCamera() {
    _webController?.runJavaScript('window.raceControls?.toggleCamera();');
  }

  void _restart() {
    setState(() {
      _finished = false;
      _finishLapMs = null;
      _finishPos = null;
      _finishPts = null;
      _saveError = null;
      _lapMs = 0;
      _kmh = 0;
      _countdownLabel = '';
    });
    _webController?.runJavaScript('window.raceControls?.restart();');
  }

  Future<void> _exitToGarage() async {
    await _restorePortrait();
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  void dispose() {
    _goHideTimer?.cancel();
    _audio.dispose();
    _server.close();
    _restorePortrait();
    super.dispose();
  }

  String _formatMs(int ms) {
    final minutes = ms ~/ 60000;
    final seconds = (ms % 60000) ~/ 1000;
    final millis = ms % 1000;
    return '$minutes:${seconds.toString().padLeft(2, '0')}.${millis.toString().padLeft(3, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final driver = driverById(widget.driverId);

    return Scaffold(
      backgroundColor: const Color(0xFF0E1118),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_bootError != null)
            Center(
              child: Text(
                'No se pudo iniciar la vista 3D: $_bootError',
                style: const TextStyle(color: Colors.white),
              ),
            )
          else if (_webController != null)
            WebViewWidget(controller: _webController!)
          else
            const Center(child: CircularProgressIndicator()),

          // Barra superior compacta en horizontal (deja libre el minimapa a la derecha).
          Positioned(
            left: 14,
            top: 10,
            right: 146,
            child: Row(
              children: [
                _HudIconBtn(icon: Icons.arrow_back, onTap: _exitToGarage),
                const SizedBox(width: 8),
                _Badge(
                  title: 'POS',
                  value: 'P$_pos/12',
                  accent: driver.primaryColor,
                ),
                const SizedBox(width: 8),
                _Badge(
                  title: trackById(widget.trackId).name.split(' ').last,
                  value: _formatMs(_lapMs),
                  accent: Colors.amberAccent,
                ),
                const Spacer(),
                _HudIconBtn(icon: Icons.videocam, onTap: _toggleCamera),
                const SizedBox(width: 6),
                _HudIconBtn(
                  icon: _audio.muted ? Icons.volume_off : Icons.volume_up,
                  onTap: () => setState(() => _audio.muted = !_audio.muted),
                ),
              ],
            ),
          ),

          // Texto gigante 3 · 2 · 1 · ¡YA! sincronizado con las 5 luces 3D del arco.
          if (_countdownLabel.isNotEmpty)
            IgnorePointer(
              child: Center(
                child: Text(
                  _countdownLabel,
                  style: TextStyle(
                    fontSize: 92,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 4,
                    color: _countdownLabel == '¡YA!'
                        ? const Color(0xFF00E676)
                        : Colors.white,
                    shadows: const [
                      Shadow(blurRadius: 24, color: Colors.black),
                    ],
                  ),
                ),
              ),
            ),

          // Controles horizontales cómodos con los dos pulgares.
          if (_ready && !_finished)
            Positioned(
              left: 18,
              right: 18,
              bottom: 12,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      _HoldBtn(
                        icon: Icons.chevron_left,
                        label: 'IZQ',
                        size: 72,
                        active: _left,
                        color: Colors.white30,
                        onChanged: (v) {
                          setState(() => _left = v);
                          _sendInput('left', v);
                        },
                      ),
                      const SizedBox(width: 12),
                      _HoldBtn(
                        icon: Icons.chevron_right,
                        label: 'DER',
                        size: 72,
                        active: _right,
                        color: Colors.white30,
                        onChanged: (v) {
                          setState(() => _right = v);
                          _sendInput('right', v);
                        },
                      ),
                    ],
                  ),
                  // Tablero central flotante.
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$_kmh',
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Text(
                          'km/h',
                          style: TextStyle(fontSize: 10, color: Colors.white60),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 96,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _offTrack ? 'FUERA PISTA' : 'DRS $_drsPct%',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  color: _offTrack
                                      ? Colors.orangeAccent
                                      : const Color(0xFF00E676),
                                ),
                              ),
                              const SizedBox(height: 3),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: (_drsPct / 100).clamp(0.0, 1.0),
                                  minHeight: 7,
                                  backgroundColor: Colors.white12,
                                  valueColor: AlwaysStoppedAnimation(
                                    _boost
                                        ? const Color(0xFFFFAB00)
                                        : const Color(0xFF00E676),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        InkWell(
                          onTap: () {
                            final next = !_autoGas;
                            setState(() => _autoGas = next);
                            _sendInput('autoGas', next);
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: _autoGas
                                  ? const Color(0xFF00E676)
                                      .withValues(alpha: 0.25)
                                  : Colors.white10,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: _autoGas
                                    ? const Color(0xFF00E676)
                                    : Colors.white24,
                              ),
                            ),
                            child: Text(
                              _autoGas ? 'AUTO' : 'MAN',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    children: [
                      _HoldBtn(
                        icon: Icons.pan_tool_outlined,
                        label: 'FRENO',
                        size: 62,
                        active: _brake,
                        color: const Color(0xFFD32F2F),
                        onChanged: (v) {
                          setState(() => _brake = v);
                          _sendInput('brake', v);
                        },
                      ),
                      const SizedBox(width: 10),
                      _HoldBtn(
                        icon: Icons.bolt,
                        label: 'DRS',
                        size: 74,
                        active: _boost,
                        color: const Color(0xFF00C853),
                        onChanged: (v) {
                          setState(() => _boost = v);
                          _sendInput('boost', v);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),

          // Tarjeta final de meta.
          if (_finished && _finishLapMs != null)
            Container(
              color: Colors.black.withValues(alpha: 0.72),
              alignment: Alignment.center,
              padding: const EdgeInsets.all(20),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 20,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.emoji_events,
                        size: 46,
                        color: Colors.amberAccent,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '¡BANDERA A CUADROS!  P$_finishPos/12  ·  $_finishPts pts',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w900,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${_formatMs(_finishLapMs!)} ($_finishLapMs ms) · '
                        '${_saveError ?? "guardada offline (pending)"}',
                        style: TextStyle(
                          color: _saveError != null
                              ? Colors.redAccent
                              : const Color(0xFF00E676),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FilledButton.icon(
                            onPressed: _restart,
                            icon: const Icon(Icons.replay),
                            label: const Text('Correr otra vez'),
                          ),
                          const SizedBox(width: 10),
                          OutlinedButton.icon(
                            onPressed: () async {
                              await _restorePortrait();
                              if (!context.mounted) return;
                              await Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => LeaderboardScreen(
                                    controller: widget.controller,
                                    trackId: widget.trackId,
                                  ),
                                ),
                              );
                              if (mounted) _enterLandscape();
                            },
                            icon: const Icon(Icons.leaderboard),
                            label: const Text('Clasificación'),
                          ),
                          const SizedBox(width: 10),
                          TextButton(
                            onPressed: _exitToGarage,
                            child: const Text('Garaje'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.title,
    required this.value,
    required this.accent,
  });

  final String title;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${title.toUpperCase()} ',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: accent,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _HudIconBtn extends StatelessWidget {
  const _HudIconBtn({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.65),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(9),
          child: Icon(icon, color: Colors.white, size: 18),
        ),
      ),
    );
  }
}

class _HoldBtn extends StatelessWidget {
  const _HoldBtn({
    required this.icon,
    required this.label,
    required this.size,
    required this.active,
    required this.color,
    required this.onChanged,
  });

  final IconData icon;
  final String label;
  final double size;
  final bool active;
  final Color color;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => onChanged(true),
      onPointerUp: (_) => onChanged(false),
      onPointerCancel: (_) => onChanged(false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 70),
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active
              ? color.withValues(alpha: 0.9)
              : Colors.black.withValues(alpha: 0.56),
          border: Border.all(
            color: active ? Colors.white : Colors.white38,
            width: active ? 2.5 : 1.5,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: size * 0.42),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 9,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
