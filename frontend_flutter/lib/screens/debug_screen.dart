import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/request.dart';
import '../state/app_state.dart';
import '../utils/labels.dart';
import '../widgets/score_badge.dart';

class DebugScreen extends StatelessWidget {
  const DebugScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AppState>(
      builder: (context, app, _) {
        final sim = app.sim;
        final all = app.requests.toList()
          ..sort(
            (a, b) =>
                (b.scoring?.compositeScore ?? -1) -
                (a.scoring?.compositeScore ?? -1),
          );

        return Scaffold(
          appBar: AppBar(title: const Text('Debug')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Sim state + admin actions
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.access_time),
                          const SizedBox(width: 8),
                          Text(
                            'Sim time: ${sim?.simNowHhmm ?? "\u2014"}  '
                            '${sim?.paused == true ? "(paused)" : "(running)"}',
                          ),
                          const Spacer(),
                          Icon(
                            app.connected ? Icons.cloud_done : Icons.cloud_off,
                            color: app.connected ? Colors.green : Colors.orange,
                          ),
                          const SizedBox(width: 4),
                          Text(app.connected ? 'SSE up' : 'SSE down'),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            icon: const Icon(Icons.restart_alt),
                            label: const Text('Reset all (re-seed)'),
                            onPressed: () async {
                              await app.api.resetAll();
                              await app.refreshAll();
                            },
                          ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.add_box_outlined),
                            label: const Text('Re-seed (idempotent)'),
                            onPressed: () async {
                              await app.api.reseed();
                              await app.refreshAll();
                            },
                          ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.refresh),
                            label: const Text('Refresh state'),
                            onPressed: app.refreshAll,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Recent fires
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Recent notifications fired',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (app.recentFires.isEmpty)
                        const Text(
                          '(none yet)',
                          style: TextStyle(color: Colors.grey),
                        )
                      else
                        ...app.recentFires.take(10).map((f) {
                          final r = app.requestById(f.requestId);
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(
                              '${formatHHMMfromMs(f.firedAtSimMs)} \u00b7 '
                              'Room ${r?.room ?? "?"} \u00b7 '
                              '${f.kind}'
                              '${f.leadMinutes > 0 ? " lead ${f.leadMinutes}m" : ""}',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                              ),
                            ),
                          );
                        }),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Per-request schedule timelines
              ...all.map((r) => _RequestDebugCard(req: r, sim: sim)),
            ],
          ),
        );
      },
    );
  }
}

class _RequestDebugCard extends StatelessWidget {
  final GuestRequest req;
  final SimState? sim;
  const _RequestDebugCard({required this.req, required this.sim});

  @override
  Widget build(BuildContext context) {
    final simNow = sim?.simNowMs ?? DateTime.now().millisecondsSinceEpoch;
    final lifecycleStatus = lifecycleStatusLabel(req, simNow);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ScoreBadge(
                  score: req.scoring?.compositeScore,
                  label: req.effectiveLabel,
                  dim: req.status == RequestStatus.fulfilled,
                ),
                const SizedBox(width: 6),
                StatusBadge(
                  status: lifecycleStatus,
                  dim: req.status == RequestStatus.fulfilled,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Room ${req.room} \u00b7 ${req.arrivalToday}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Text(
                  'state: ${req.scoringState.name} / ${req.status.name}',
                  style: const TextStyle(fontSize: 11, color: Colors.black54),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              snippet(req.text, max: 90),
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 2),
            Text(
              'owner: ${req.ownerDepartment?.text ?? "unassigned"} '
              '\u00b7 acknowledged: ${req.acknowledgedAtSimMs == null ? "no" : formatHHMMfromMs(req.acknowledgedAtSimMs!)}',
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 8),
            if (req.fires.isEmpty)
              const Text(
                '  (no fires scheduled)',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              )
            else
              ...req.fires.map((f) {
                final fired = f.firedAtSimMs != null;
                final scheduleActive = req.isAssigned && !req.isAcknowledged;
                final due =
                    !fired &&
                    scheduleActive &&
                    f.fireAtSimMs <= simNow &&
                    simNow < req.arrivalEpochMs;
                final color = fired
                    ? Colors.green
                    : (due ? Colors.orange : Colors.grey);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 1),
                  child: Row(
                    children: [
                      Icon(
                        fired
                            ? Icons.check_circle
                            : (due ? Icons.bolt : Icons.schedule),
                        size: 14,
                        color: color,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'lead ${f.leadMinutes.toString().padLeft(3)}m \u00b7 '
                        'at ${formatHHMMfromMs(f.fireAtSimMs)}'
                        '${fired ? "  fired ${formatHHMMfromMs(f.firedAtSimMs!)}" : (due ? "  DUE" : "")}',
                        style: TextStyle(
                          fontSize: 12,
                          fontFamily: 'monospace',
                          color: color,
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
