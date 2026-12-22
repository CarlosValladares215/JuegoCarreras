import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../audio/race_audio.dart';
import '../data/catalog.dart';
import '../data/levels.dart';
import '../game/local_asset_server.dart';
import '../logic/race_controller.dart';
import 'leaderboard_screen.dart';

/// Carrera 3D vertical usando `car.glb` real de Blender (12 clones repintados
/// por equipo), múltiples vueltas, niveles de dificultad, colisiones y obstáculos.
class RaceScreen extends StatefulWidget {
  const RaceScreen({
    super.key,
    required this.controller,
    required this.driverId,
    required this.trackId,
    required this.level,
  });

  final RaceController controller;
  final String driverId;
  final String trackId;
  final RaceLevel level;

  @override
  State<RaceScreen> createState() => _RaceScreenState();
}

class _RaceScreenState extends State<RaceScreen> {
  final LocalAssetServer _server = LocalAssetServer();
  final RaceAudio _audio = RaceAudio();

  WebViewController? _webController;
  String? _bootError;

  int _kmh = 0;
  int _pos = 6;
  int _lapMs = 0;
  int _drsPct = 100;
  int _takedowns = 0;
  int _currentLap = 1;
  late int _totalLaps = widget.level.laps;
  int _hpPct = 100;
  int _shieldSec = 0;
  bool _isInvincible = false;
  int _stars = 0;
  int _bonusPts = 0;
  bool _offTrack = false;
  bool _autoGas = true;
  bool _ready = false;
  bool _wrecked = false;

  String _countdownLabel = '';
  String _eventText = '';
  Color _eventColor = Colors.amberAccent;
  Timer? _goHideTimer;
  Timer? _eventHideTimer;

  bool _left = false;
  bool _right = false;
  bool _brake = false;
  bool _boost = false;

  bool _finished = false;
  int? _finishBestLapMs;
  int? _finishPos;
  int? _finishPts;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    _boot3D();
  }

  Future<void> _boot3D() async {
    try {
      final url = await _server.startRace(
        trackId: widget.trackId,
        driverId: widget.driverId,
        laps: widget.level.laps,
        level: widget.level.level,
        botScale: widget.level.botSpeedScale,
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

  void _flashEvent(String text, Color color) {
    _eventHideTimer?.cancel();
    setState(() {
      _eventText = text;
      _eventColor = color;
    });
    _eventHideTimer = Timer(const Duration(milliseconds: 1100), () {
      if (mounted) setState(() => _eventText = '');
    });
  }

  void _onBridgeMessage(String msg) {
    if (!mounted) return;
    if (msg == 'ready') {
      setState(() => _ready = true);
      return;
    }
    if (msg.startsWith('cd:')) {
      _audio.playCountdown();
      HapticFeedback.mediumImpact();
      setState(() => _countdownLabel = msg.substring(3));
      return;
    }
    if (msg == 'go') {
      _audio.playGo();
      _audio.startMusic();
      HapticFeedback.heavyImpact();
      setState(() => _countdownLabel = '¡YA!');
      _goHideTimer?.cancel();
      _goHideTimer = Timer(const Duration(milliseconds: 850), () {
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
    if (msg.startsWith('lap:')) {
      final parts = msg.split(':');
      if (parts.length >= 4) {
        final cur = int.tryParse(parts[1]) ?? _currentLap;
        final total = int.tryParse(parts[2]) ?? _totalLaps;
        final lapMs = int.tryParse(parts[3]);
        _audio.playCountdown();
        HapticFeedback.mediumImpact();
        setState(() {
          _currentLap = cur;
          _totalLaps = total;
        });
        if (lapMs != null && lapMs > 40000) {
          _persistLap(lapMs);
        }
        _flashEvent(
          cur == total ? '¡ÚLTIMA VUELTA!' : 'VUELTA $cur/$total',
          cur == total ? Colors.amberAccent : const Color(0xFF00E676),
        );
      }
      return;
    }
    if (msg.startsWith('evt:')) {
      switch (msg.substring(4)) {
        case 'crash':
          _audio.playCrash();
          HapticFeedback.heavyImpact();
          _flashEvent('¡CHOQUE!', Colors.orangeAccent);
          break;
        case 'takedown':
          _audio.playCrash();
          HapticFeedback.vibrate();
          _flashEvent('¡DERRIBO! +NITRO', const Color(0xFF00E5FF));
          break;
        case 'explode':
          _audio.playExplosion();
          HapticFeedback.vibrate();
          _flashEvent('¡EXPLOSIÓN! +NITRO', Colors.deepOrangeAccent);
          break;
        case 'repair':
          _audio.playGo();
          HapticFeedback.lightImpact();
          _flashEvent('+30 SALUD', const Color(0xFF00E676));
          break;
        case 'danger':
          _audio.playCountdown();
          HapticFeedback.mediumImpact();
          _flashEvent('¡RIVALES AGRESIVOS!', Colors.redAccent);
          break;
        case 'star':
          _audio.playStar();
          HapticFeedback.lightImpact();
          _flashEvent('★ +50 PTS!', Colors.amberAccent);
          break;
        case 'shield':
          _audio.playShield();
          HapticFeedback.mediumImpact();
          _flashEvent('🛡 INVENCIBLE 6s', const Color(0xFF00E5FF));
          break;
        case 'barrier':
          _audio.playCrash();
          HapticFeedback.heavyImpact();
          _flashEvent('¡BARRERA!', Colors.redAccent);
          break;
        case 'cone':
          HapticFeedback.lightImpact();
          _flashEvent('¡CONO!', Colors.deepOrangeAccent);
          break;
        case 'oil':
          HapticFeedback.mediumImpact();
          _flashEvent('¡ACEITE!', Colors.purpleAccent);
          break;
        case 'pad':
          _audio.playBoost();
          HapticFeedback.mediumImpact();
          _flashEvent('¡NITRO BOOST!', const Color(0xFF00E5FF));
          break;
        case 'near':
          _flashEvent('¡CASI! +NITRO', Colors.amberAccent);
          break;
      }
      return;
    }
    if (msg.startsWith('hud:')) {
      final parts = msg.split(':');
      if (parts.length >= 11) {
        setState(() {
          _kmh = int.tryParse(parts[1]) ?? _kmh;
          _pos = int.tryParse(parts[2]) ?? _pos;
          _lapMs = int.tryParse(parts[3]) ?? _lapMs;
          _drsPct = int.tryParse(parts[4]) ?? _drsPct;
          _offTrack = parts[5] == '1';
          _takedowns = int.tryParse(parts[6]) ?? _takedowns;
          _currentLap = int.tryParse(parts[7]) ?? _currentLap;
          _totalLaps = int.tryParse(parts[8]) ?? _totalLaps;
          _hpPct = int.tryParse(parts[9]) ?? _hpPct;
          _shieldSec = int.tryParse(parts[10]) ?? _shieldSec;
          if (parts.length >= 13) {
            _stars = int.tryParse(parts[11]) ?? _stars;
            _bonusPts = int.tryParse(parts[12]) ?? _bonusPts;
          }
          if (parts.length >= 14) {
            _isInvincible = parts[13] == '1';
          }
        });
      }
      return;
    }
    if (msg.startsWith('wrecked:')) {
      final parts = msg.split(':');
      _audio.stopMusic();
      _audio.playExplosion();
      HapticFeedback.vibrate();
      setState(() {
        _wrecked = true;
        _hpPct = 0;
        if (parts.length >= 4) {
          _takedowns = int.tryParse(parts[3]) ?? _takedowns;
        }
        if (parts.length >= 6) {
          _stars = int.tryParse(parts[4]) ?? _stars;
          _bonusPts = int.tryParse(parts[5]) ?? _bonusPts;
        }
      });
      return;
    }
    if (msg.startsWith('finish:')) {
      final parts = msg.split(':');
      if (parts.length >= 4) {
        final bestMs = int.tryParse(parts[1]) ?? 65000;
        final pos = int.tryParse(parts[2]) ?? _pos;
        final pts = int.tryParse(parts[3]) ?? 0;
        final td =
            parts.length >= 5 ? (int.tryParse(parts[4]) ?? _takedowns) : _takedowns;
        final sc = parts.length >= 7 ? (int.tryParse(parts[6]) ?? _stars) : _stars;
        final bp = parts.length >= 8 ? (int.tryParse(parts[7]) ?? _bonusPts) : _bonusPts;
        _audio.stopMusic();
        _audio.playFinish();
        HapticFeedback.heavyImpact();
        setState(() {
          _finished = true;
          _finishBestLapMs = bestMs;
          _finishPos = pos;
          _finishPts = pts;
          _takedowns = td;
          _stars = sc;
          _bonusPts = bp;
        });
        _persistLap(bestMs);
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
      _wrecked = false;
      _hpPct = 100;
      _isInvincible = false;
      _stars = 0;
      _bonusPts = 0;
      _finishBestLapMs = null;
      _finishPos = null;
      _finishPts = null;
      _saveError = null;
      _lapMs = 0;
      _kmh = 0;
      _takedowns = 0;
      _currentLap = 1;
      _countdownLabel = '';
      _eventText = '';
    });
    _webController?.runJavaScript('window.raceControls?.restart();');
  }

  @override
  void dispose() {
    _goHideTimer?.cancel();
    _eventHideTimer?.cancel();
    _audio.dispose();
    _server.close();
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
      body: SafeArea(
        child: Stack(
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

            // Barra superior vertical compacta con nivel y vuelta actual.
            Positioned(
              left: 10,
              right: 10,
              top: 8,
              child: Row(
                children: [
                  _HudIconBtn(
                    icon: Icons.arrow_back,
                    onTap: () => Navigator.of(context).pop(true),
                  ),
                  const SizedBox(width: 6),
                  _Badge(
                    title: 'NVL ${widget.level.level}',
                    value: 'P$_pos/12',
                    accent: driver.primaryColor,
                  ),
                  const SizedBox(width: 6),
                  _Badge(
                    title: 'VTA',
                    value: '$_currentLap/$_totalLaps',
                    accent: widget.level.accentColor,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _Badge(
                      title: 'TIEMPO',
                      value: _formatMs(_lapMs),
                      accent: Colors.amberAccent,
                    ),
                  ),
                  const SizedBox(width: 6),
                  _HudIconBtn(icon: Icons.videocam, onTap: _toggleCamera),
                  const SizedBox(width: 4),
                  _HudIconBtn(
                    icon: _audio.muted ? Icons.volume_off : Icons.volume_up,
                    onTap: () => setState(() => _audio.setMuted(!_audio.muted)),
                  ),
                ],
              ),
            ),

            // Banner de eventos en carrera (choque, vuelta, boost, derribo).
            if (_eventText.isNotEmpty)
              Positioned(
                top: 112,
                left: 20,
                right: 20,
                child: IgnorePointer(
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: _eventColor, width: 2),
                      ),
                      child: Text(
                        _eventText,
                        style: TextStyle(
                          color: _eventColor,
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.4,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            // Semáforo 3 · 2 · 1 · ¡YA!
            if (_countdownLabel.isNotEmpty)
              IgnorePointer(
                child: Center(
                  child: Text(
                    _countdownLabel,
                    style: TextStyle(
                      fontSize: 88,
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

            // Barra de salud (HP) + estrellas recolectadas debajo del HUD superior.
            Positioned(
              left: 14,
              top: 60,
              child: Row(
                children: [
                  Container(
                    width: 148,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.68),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _hpPct > 55
                            ? const Color(0xFF00E676)
                            : (_hpPct > 25
                                ? Colors.amberAccent
                                : Colors.redAccent),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _isInvincible
                              ? '🛡 INVENCIBLE ${_shieldSec}s'
                              : (_shieldSec > 0
                                  ? 'ESCUDO ${_shieldSec}s · HP $_hpPct%'
                                  : 'SALUD $_hpPct%'),
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            color: _shieldSec > 0
                                ? const Color(0xFF00E5FF)
                                : (_hpPct > 55
                                    ? const Color(0xFF00E676)
                                    : (_hpPct > 25
                                        ? Colors.amberAccent
                                        : Colors.redAccent)),
                          ),
                        ),
                        const SizedBox(height: 2),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: (_hpPct / 100).clamp(0.0, 1.0),
                            minHeight: 6,
                            backgroundColor: Colors.white12,
                            valueColor: AlwaysStoppedAnimation(
                              _hpPct > 55
                                  ? const Color(0xFF00E676)
                                  : (_hpPct > 25
                                      ? Colors.amberAccent
                                      : Colors.redAccent),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _Badge(
                    title: '★ BONUS',
                    value: '$_stars (+$_bonusPts)',
                    accent: Colors.amberAccent,
                  ),
                ],
              ),
            ),

            // Controles verticales.
            if (_ready && !_finished && !_wrecked)
              Positioned(
                left: 14,
                right: 14,
                bottom: 14,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.end,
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
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    '$_kmh',
                                    style: const TextStyle(
                                      fontSize: 28,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Text(
                                    'km/h',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: Colors.white60,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              SizedBox(
                                width: 108,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: LinearProgressIndicator(
                                    value: (_drsPct / 100).clamp(0.0, 1.0),
                                    minHeight: 7,
                                    backgroundColor: Colors.white12,
                                    valueColor: AlwaysStoppedAnimation(
                                      _boost
                                          ? const Color(0xFFFFAB00)
                                          : const Color(0xFF00E5FF),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _offTrack
                                        ? 'FUERA PISTA'
                                        : 'NITRO $_drsPct%',
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                      color: _offTrack
                                          ? Colors.orangeAccent
                                          : const Color(0xFF00E5FF),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  GestureDetector(
                                    onTap: () {
                                      final next = !_autoGas;
                                      setState(() => _autoGas = next);
                                      _sendInput('autoGas', next);
                                    },
                                    child: Text(
                                      _autoGas ? '[AUTO]' : '[MAN]',
                                      style: const TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF00E676),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        _HoldBtn(
                          icon: Icons.bolt,
                          label: 'NITRO',
                          size: 68,
                          active: _boost,
                          color: const Color(0xFF00B8D4),
                          onChanged: (v) {
                            setState(() => _boost = v);
                            _sendInput('boost', v);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _HoldBtn(
                          icon: Icons.chevron_left,
                          label: 'IZQ',
                          size: 86,
                          active: _left,
                          color: Colors.white30,
                          onChanged: (v) {
                            setState(() => _left = v);
                            _sendInput('left', v);
                          },
                        ),
                        _HoldBtn(
                          icon: Icons.chevron_right,
                          label: 'DER',
                          size: 86,
                          active: _right,
                          color: Colors.white30,
                          onChanged: (v) {
                            setState(() => _right = v);
                            _sendInput('right', v);
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),

            // Tarjeta cuando el auto explota por llegar a 0 de salud.
            if (_wrecked)
              Container(
                color: Colors.black.withValues(alpha: 0.78),
                alignment: Alignment.center,
                padding: const EdgeInsets.all(22),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.local_fire_department,
                          size: 54,
                          color: Colors.deepOrangeAccent,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '¡AUTO DESTRUIDO!',
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(
                                fontWeight: FontWeight.w900,
                                color: Colors.redAccent,
                              ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Vuelta $_currentLap/$_totalLaps · KO: $_takedowns · ★ $_stars (+$_bonusPts pts)',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _restart,
                            icon: const Icon(Icons.replay),
                            label: const Text('Reintentar carrera'),
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(true),
                          child: const Text('Volver al garaje'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // Tarjeta final de carrera.
            if (_finished && _finishBestLapMs != null)
              Container(
                color: Colors.black.withValues(alpha: 0.75),
                alignment: Alignment.center,
                padding: const EdgeInsets.all(22),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.emoji_events,
                          size: 52,
                          color: Colors.amberAccent,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '¡CARRERA COMPLETADA!',
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Nivel ${widget.level.level} (${widget.level.title}) · $_totalLaps vueltas',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'P$_finishPos/12  ·  $_finishPts pts  ·  KO: $_takedowns\n★ Estrellas: $_stars (+$_bonusPts pts bonus)',
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(
                                color: driver.primaryColor,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Mejor vuelta: ${_formatMs(_finishBestLapMs!)}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _saveError ?? 'Vueltas guardadas offline (pending)',
                          style: TextStyle(
                            color: _saveError != null
                                ? Colors.redAccent
                                : const Color(0xFF00E676),
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _restart,
                            icon: const Icon(Icons.replay),
                            label: const Text('Correr de nuevo'),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => LeaderboardScreen(
                                    controller: widget.controller,
                                    trackId: widget.trackId,
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.leaderboard),
                            label: const Text('Ver clasificación'),
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(true),
                          child: const Text('Volver al garaje'),
                        ),
                      ],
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.68),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.6)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 8,
              fontWeight: FontWeight.w800,
              color: accent,
              letterSpacing: 0.8,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13,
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
      color: Colors.black.withValues(alpha: 0.68),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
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
              : Colors.black.withValues(alpha: 0.58),
          border: Border.all(
            color: active ? Colors.white : Colors.white38,
            width: active ? 2.5 : 1.5,
          ),
          boxShadow: active
              ? [BoxShadow(color: color.withValues(alpha: 0.55), blurRadius: 14)]
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: size * 0.44),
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
