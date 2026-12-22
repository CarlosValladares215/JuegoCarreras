import 'package:flutter/material.dart';

import '../data/catalog.dart';
import '../data/models.dart';
import '../logic/race_controller.dart';

class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({
    super.key,
    required this.controller,
    required this.trackId,
  });

  final RaceController controller;
  final String trackId;

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  late Future<LeaderboardSnapshot> _snapshot;

  @override
  void initState() {
    super.initState();
    // Siempre lee de SQLite; nunca bloquea esperando red.
    _snapshot = widget.controller.readLeaderboard(widget.trackId);
  }

  String _formatSyncDate(DateTime? dt) {
    if (dt == null) return 'Sin sincronizar aún';
    final local = dt.toLocal();
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}:'
        '${local.second.toString().padLeft(2, '0')}';
  }

  String _formatMs(int ms) {
    final minutes = ms ~/ 60000;
    final seconds = (ms % 60000) ~/ 1000;
    final millis = ms % 1000;
    return '$minutes:${seconds.toString().padLeft(2, '0')}.${millis.toString().padLeft(3, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Clasificación · ${trackLabel(widget.trackId)}')),
      body: FutureBuilder<LeaderboardSnapshot>(
        future: _snapshot,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text('No se pudo leer la clasificación: ${snapshot.error}'),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snapshot.data!;
          return Column(
            children: [
              MaterialBanner(
                content: Text(
                  'Última sincronización: ${_formatSyncDate(data.lastSyncedAt)} · '
                  'Pendientes: ${data.pendingCount}'
                  '${data.rejectedCount > 0 ? ' · Rechazadas: ${data.rejectedCount}' : ''}',
                ),
                actions: [
                  TextButton(
                    onPressed: () => setState(() {
                      _snapshot =
                          widget.controller.readLeaderboard(widget.trackId);
                    }),
                    child: const Text('Actualizar'),
                  ),
                ],
              ),
              Expanded(
                child: data.entries.isEmpty
                    ? const Center(
                        child: Text(
                          'Aún no hay vueltas registradas localmente en este circuito.',
                        ),
                      )
                    : ListView.builder(
                        itemCount: data.entries.length,
                        itemBuilder: (context, index) {
                          final entry = data.entries[index];
                          final driver = driverById(entry.driverId);
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: driver.primaryColor,
                              foregroundColor: Colors.white,
                              child: Text(
                                '${entry.position}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            title: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    driverLabel(entry.driverId),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (entry.isProvisional) ...[
                                  const SizedBox(width: 8),
                                  const Chip(
                                    label: Text('Provisional'),
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                  ),
                                ],
                              ],
                            ),
                            subtitle: Text(
                              '${_formatMs(entry.bestLapMs)} (${entry.bestLapMs} ms)',
                            ),
                            trailing: Text(
                              '${entry.points} pts',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
