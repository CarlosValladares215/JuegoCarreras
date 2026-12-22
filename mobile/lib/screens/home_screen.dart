import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../audio/race_audio.dart';
import '../data/catalog.dart';
import '../data/levels.dart';
import '../logic/race_controller.dart';
import '../widgets/f1_car_viewer.dart';
import 'leaderboard_screen.dart';
import 'race_screen.dart';

const _simulatedLapDuration = Duration(seconds: 8);

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    this.carViewer,
    this.simulationDuration = _simulatedLapDuration,
  });

  final RaceController controller;

  /// Permite sustituir el visor 3D nativo (WebView) en pruebas de widgets.
  final Widget? carViewer;
  final Duration simulationDuration;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _driverId = catalogDrivers.first.id;
  String _trackId = catalogTracks.first.id;
  int _selectedLevel = 1;

  final RaceAudio _audio = RaceAudio();
  Timer? _ticker;
  bool _isSimulating = false;
  bool _isSyncing = false;
  int _targetLapMs = 0;
  int _displayLapMs = 0;
  int _pendingTotal = 0;
  int _rejectedTotal = 0;
  DateTime? _lastSyncedAt;
  String? _message;
  int? _lastLapMs;
  DateTime? _simStartedAt;

  @override
  void initState() {
    super.initState();
    _refreshCounters();
  }

  Future<void> _refreshCounters() async {
    try {
      final pending = await widget.controller.pendingCount();
      final rejected = await widget.controller.rejectedCount();
      final syncedAt = await widget.controller.lastSyncedAt(_trackId);
      if (!mounted) return;
      setState(() {
        _pendingTotal = pending;
        _rejectedTotal = rejected;
        _lastSyncedAt = syncedAt;
      });
    } catch (_) {
      // En pruebas de widgets sin SQLite nativo se conservan los valores en memoria.
    }
  }

  Future<void> _openRaceScreen() async {
    final level = levelByNumber(_selectedLevel);
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => RaceScreen(
          controller: widget.controller,
          driverId: _driverId,
          trackId: _trackId,
          level: level,
        ),
      ),
    );
    await _refreshCounters();
  }

  Future<void> _startSimulatedLap() async {
    if (_isSimulating) return;

    final targetMs = widget.controller.generateSimulatedLapMs();
    final startedAt = DateTime.now();
    _audio.playGo();
    HapticFeedback.mediumImpact();
    setState(() {
      _isSimulating = true;
      _targetLapMs = targetMs;
      _displayLapMs = 0;
      _simStartedAt = startedAt;
      _message = 'Vuelta simulada en progreso...';
    });

    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 80), (timer) {
      if (!mounted || !_isSimulating || _simStartedAt == null) {
        timer.cancel();
        return;
      }
      final elapsed = DateTime.now().difference(_simStartedAt!).inMilliseconds;
      final totalMs = widget.simulationDuration.inMilliseconds;
      final progress = (elapsed / totalMs).clamp(0.0, 1.0);
      setState(() => _displayLapMs = (_targetLapMs * progress).round());

      if (progress >= 1.0) {
        timer.cancel();
        _finishSimulatedLap(_targetLapMs);
      }
    });
  }

  Future<void> _finishSimulatedLap(int lapMs) async {
    try {
      await widget.controller.saveLap(
        driverId: _driverId,
        trackId: _trackId,
        lapMs: lapMs,
      );
      _audio.playFinish();
      final pending = await widget.controller.pendingCount();
      if (!mounted) return;
      setState(() {
        _isSimulating = false;
        _lastLapMs = lapMs;
        _pendingTotal = pending;
        _message = 'Vuelta guardada localmente (pending)';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSimulating = false;
        _message = 'No se pudo guardar la vuelta: $error';
      });
    }
  }

  Future<void> _synchronize() async {
    if (_isSyncing) return;
    setState(() {
      _isSyncing = true;
      _message = 'Sincronizando con el servidor...';
    });
    try {
      final summary = await widget.controller.synchronize();
      await _refreshCounters();
      if (!mounted) return;
      setState(() {
        _message = 'Sincronización lista: '
            '${summary.accepted} nuevas, '
            '${summary.duplicated} duplicadas, '
            '${summary.rejected} rechazadas.';
      });
    } catch (error) {
      await _refreshCounters();
      if (!mounted) return;
      setState(() {
        _message =
            'No se pudo sincronizar (se reintentará sin duplicados): $error';
      });
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _audio.dispose();
    super.dispose();
  }

  String _formatMs(int ms) {
    final minutes = ms ~/ 60000;
    final seconds = (ms % 60000) ~/ 1000;
    final millis = ms % 1000;
    return '$minutes:${seconds.toString().padLeft(2, '0')}.${millis.toString().padLeft(3, '0')}';
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return 'Nunca';
    final local = dt.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}:'
        '${local.second.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final selectedDriver = driverById(_driverId);
    final selectedTrack = trackById(_trackId);
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.sports_motorsports, color: Color(0xFFE10600)),
            SizedBox(width: 10),
            Text(
              'FORMULA UNO',
              style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.4),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Chip(
              label: const Text('OFFLINE-FIRST', style: TextStyle(fontSize: 10)),
              visualDensity: VisualDensity.compact,
              side: BorderSide(color: colorScheme.primary.withValues(alpha: 0.5)),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 22),
        children: [
          DropdownButtonFormField<String>(
            value: _driverId,
            decoration: const InputDecoration(labelText: 'Piloto'),
            items: catalogDrivers
                .map(
                  (driver) => DropdownMenuItem(
                    value: driver.id,
                    child: Row(
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: driver.primaryColor,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white54, width: 1),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '#${driver.number} ${driver.name} · ${driver.team}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
            onChanged: _isSimulating
                ? null
                : (value) => setState(() => _driverId = value!),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _trackId,
            decoration: const InputDecoration(labelText: 'Circuito'),
            items: catalogTracks
                .map(
                  (track) => DropdownMenuItem(
                    value: track.id,
                    child: Row(
                      children: [
                        Icon(Icons.route, size: 16, color: track.badgeColor),
                        const SizedBox(width: 8),
                        Text(track.name),
                      ],
                    ),
                  ),
                )
                .toList(),
            onChanged: _isSimulating
                ? null
                : (value) {
                    setState(() => _trackId = value!);
                    _refreshCounters();
                  },
          ),
          const SizedBox(height: 6),
          Text(
            selectedTrack.subtitle,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: selectedTrack.badgeColor),
          ),
          const SizedBox(height: 12),
          // Selector de niveles (1..5) con vueltas y dificultad progresivas.
          SizedBox(
            height: 62,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: raceLevels.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final lvl = raceLevels[index];
                final active = lvl.level == _selectedLevel;
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _isSimulating
                      ? null
                      : () {
                          setState(() {
                            _selectedLevel = lvl.level;
                            _trackId = lvl.trackId;
                          });
                          _refreshCounters();
                        },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: active
                          ? lvl.accentColor.withValues(alpha: 0.22)
                          : const Color(0xFF171C26),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: active ? lvl.accentColor : const Color(0xFF2A3346),
                        width: active ? 1.8 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'NVL ${lvl.level} · ${lvl.title}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: active ? Colors.white : Colors.white70,
                          ),
                        ),
                        Text(
                          '${lvl.laps} vtas · ${lvl.difficultyLabel} · ${lvl.damageScale}x daño',
                          style: TextStyle(
                            fontSize: 10,
                            color: active ? lvl.accentColor : Colors.white54,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          widget.carViewer ??
              F1CarViewer(
                teamColor: selectedDriver.primaryColor,
                accentColor: selectedDriver.accentColor,
                badgeText: '#${selectedDriver.number} ${selectedDriver.team}',
              ),
          const SizedBox(height: 10),
          // Estadísticas diferenciadas del monoplaza y tipo de rival IA.
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${selectedDriver.name} · ${selectedDriver.maxHp} HP',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                      Chip(
                        label: Text(
                          'IA: ${selectedDriver.behaviorLabel}',
                          style: const TextStyle(fontSize: 10),
                        ),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      _MiniStat('VEL', selectedDriver.topSpeedRating, Colors.redAccent),
                      const SizedBox(width: 8),
                      _MiniStat('ACE', selectedDriver.accelRating, Colors.amberAccent),
                      const SizedBox(width: 8),
                      _MiniStat('HP', selectedDriver.armorRating, const Color(0xFF00E676)),
                      const SizedBox(width: 8),
                      _MiniStat('MAN', selectedDriver.handlingRating, const Color(0xFF29B6F6)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Botón principal: carrera 3D vertical con niveles y múltiples vueltas.
          SizedBox(
            height: 54,
            child: FilledButton.icon(
              onPressed: _isSimulating ? null : _openRaceScreen,
              icon: const Icon(Icons.play_arrow_rounded, size: 28),
              label: Text(
                'INICIAR CARRERA 3D (${levelByNumber(_selectedLevel).laps} VUELTAS)',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Simulación rápida de 8 s para cumplir también la prueba ágil del prompt.
          OutlinedButton.icon(
            onPressed: _isSimulating ? null : _startSimulatedLap,
            icon: const Icon(Icons.flag),
            label: Text(
              _isSimulating
                  ? 'Simulando: ${_formatMs(_displayLapMs)}'
                  : 'Iniciar / Registrar vuelta',
            ),
          ),
          if (_isSimulating) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: _targetLapMs == 0 ? 0 : _displayLapMs / _targetLapMs,
            ),
          ],
          if (_lastLapMs != null && !_isSimulating) ...[
            const SizedBox(height: 10),
            Text(
              'Última: ${_formatMs(_lastLapMs!)} ($_lastLapMs ms)',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ],
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _isSyncing ? null : _synchronize,
            icon: _isSyncing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
            label: Text(_isSyncing ? 'Sincronizando...' : 'Sincronizar'),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Chip(
                avatar: Icon(Icons.cloud_upload_outlined,
                    size: 18, color: colorScheme.primary),
                label: Text('Pendientes: $_pendingTotal'),
              ),
              if (_rejectedTotal > 0)
                Chip(
                  avatar: Icon(Icons.error_outline,
                      size: 18, color: colorScheme.error),
                  label: Text('Rechazadas: $_rejectedTotal'),
                ),
              Chip(
                avatar: const Icon(Icons.schedule, size: 18),
                label: Text('Últ. sync: ${_formatDate(_lastSyncedAt)}'),
              ),
            ],
          ),
          TextButton.icon(
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => LeaderboardScreen(
                    controller: widget.controller,
                    trackId: _trackId,
                  ),
                ),
              );
              await _refreshCounters();
            },
            icon: const Icon(Icons.leaderboard),
            label: const Text('Ver clasificación'),
          ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _message!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.label, this.value, this.color);

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label $value',
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: value / 100,
              minHeight: 5,
              backgroundColor: Colors.white12,
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
        ],
      ),
    );
  }
}
