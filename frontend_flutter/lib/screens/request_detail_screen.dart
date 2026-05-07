import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/request.dart';
import '../state/app_state.dart';
import '../utils/labels.dart';
import '../widgets/score_badge.dart';

class RequestDetailScreen extends StatelessWidget {
  final String id;
  const RequestDetailScreen({super.key, required this.id});

  String _countdown(int simNowMs, int arrivalMs) {
    final diff = arrivalMs - simNowMs;
    if (diff <= 0) return 'OVERDUE';
    final mins = (diff / 60000).round();
    if (mins < 60) return 'in ${mins}m';
    final h = mins ~/ 60;
    final m = mins % 60;
    return 'in ${h}h ${m.toString().padLeft(2, '0')}m';
  }

  Widget _subScoreRow(String label, int value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 180,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
          Expanded(
            child: LinearProgressIndicator(
              value: (value / 100).clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: Colors.grey.shade200,
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 32,
            child: Text(
              value.toString(),
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _nextFireText(GuestRequest r, int simNowMs) {
    if (r.status == RequestStatus.fulfilled) {
      return 'Fulfilled \u2014 no further notifications.';
    }
    if (r.scoring == null) return 'Awaiting AI scoring \u2014 no schedule yet.';
    final lead = _finalReminderLead(r.effectiveLabel);
    if (r.finalReminderFiredAtSimMs != null) {
      return 'Final near-arrival reminder fired ${formatHHMMfromMs(r.finalReminderFiredAtSimMs!)}.';
    }
    if (!r.isAssigned) {
      if (lead == null) {
        return 'Inactive until assigned. Assignment-required notification was sent after scoring.';
      }
      final fireAt = r.arrivalEpochMs - lead * 60000;
      if (simNowMs >= fireAt && simNowMs < r.arrivalEpochMs) {
        return 'Inactive until assigned, but final near-arrival reminder is due now (lead=${lead}m).';
      }
      if (simNowMs < fireAt) {
        final minutesAway = ((fireAt - simNowMs) / 60000).round();
        return 'Inactive until assigned. Final near-arrival reminder ${formatHHMMfromMs(fireAt)} (in ${minutesAway}m).';
      }
      return 'Inactive until assigned. Final reminder window has passed.';
    }
    if (r.isAcknowledged) {
      if (lead == null) {
        return 'Acknowledged \u2014 normal schedule stopped. No final reminder for this band.';
      }
      final fireAt = r.arrivalEpochMs - lead * 60000;
      if (simNowMs >= fireAt && simNowMs < r.arrivalEpochMs) {
        return 'Acknowledged \u2014 final reminder due now (lead=${lead}m).';
      }
      if (simNowMs < fireAt) {
        final minutesAway = ((fireAt - simNowMs) / 60000).round();
        return 'Acknowledged \u2014 final reminder ${formatHHMMfromMs(fireAt)} (in ${minutesAway}m).';
      }
      return 'Acknowledged \u2014 final reminder window has passed.';
    }
    final upcoming =
        r.fires
            .where((f) => f.firedAtSimMs == null && f.fireAtSimMs > simNowMs)
            .toList()
          ..sort((a, b) => a.fireAtSimMs.compareTo(b.fireAtSimMs));
    if (upcoming.isEmpty) {
      // any unfired with fireAt <= now and < arrival? Could fire now.
      final dueNow = r.fires.any(
        (f) =>
            f.firedAtSimMs == null &&
            f.fireAtSimMs <= simNowMs &&
            simNowMs < r.arrivalEpochMs,
      );
      if (dueNow) return 'Due now (next tick).';
      return 'No more scheduled notifications.';
    }
    final next = upcoming.first;
    final hhmm = formatHHMMfromMs(next.fireAtSimMs);
    final minutesAway = ((next.fireAtSimMs - simNowMs) / 60000).round();
    return 'Next: $hhmm (in ${minutesAway}m, lead=${next.leadMinutes}m)';
  }

  int? _finalReminderLead(Label label) {
    switch (label) {
      case Label.critical:
        return 15;
      case Label.high:
        return 10;
      case Label.medium:
      case Label.low:
      case Label.unscored:
        return null;
    }
  }

  String _workflowState(GuestRequest r) {
    if (r.status == RequestStatus.fulfilled) return 'Fulfilled';
    if (!r.isAssigned) return 'Needs assignment';
    if (!r.isAcknowledged) return 'Assigned, waiting for acknowledgement';
    return 'Acknowledged, in progress';
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppState>(
      builder: (context, app, _) {
        final r = app.requestById(id);
        if (r == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Request')),
            body: const Center(child: Text('Request not found.')),
          );
        }
        final simNowMs =
            app.sim?.simNowMs ?? DateTime.now().millisecondsSinceEpoch;
        final fulfilled = r.status == RequestStatus.fulfilled;
        final scoring = r.scoring;
        final lifecycleStatus = lifecycleStatusLabel(r, simNowMs);

        return Scaffold(
          appBar: AppBar(
            title: Text('Room ${r.room}'),
            actions: [
              IconButton(
                tooltip: 'Delete',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('Delete request?'),
                      content: Text(snippet(r.text, max: 100)),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(c).pop(false),
                          child: const Text('Cancel'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(c).pop(true),
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.red,
                          ),
                          child: const Text('Delete'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await app.api.deleteRequest(r.id);
                    if (context.mounted) Navigator.of(context).pop();
                  }
                },
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Header card: arrival + countdown + label
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          ScoreBadge(
                            score: scoring?.compositeScore,
                            label: r.effectiveLabel,
                          ),
                          const SizedBox(width: 8),
                          StatusBadge(status: lifecycleStatus),
                          const Spacer(),
                          Text(
                            'Arrives ${r.arrivalToday}',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _countdown(simNowMs, r.arrivalEpochMs),
                        style: TextStyle(
                          color: simNowMs >= r.arrivalEpochMs && !fulfilled
                              ? Colors.red
                              : Colors.black54,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        r.text,
                        style: const TextStyle(fontSize: 16, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // AI assessment
              if (r.scoringState == ScoringState.pending)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 12),
                        Text('AI is scoring this request\u2026'),
                      ],
                    ),
                  ),
                ),
              if (r.scoringState == ScoringState.failed)
                Card(
                  color: Colors.amber.shade50,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          color: Colors.amber.shade800,
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'Scoring failed (LLM error). Retry to re-run.',
                          ),
                        ),
                        ElevatedButton(
                          onPressed: () => app.api.rescore(r.id),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
              if (scoring != null)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'AI risk assessment',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _subScoreRow(
                          'Guest impact',
                          scoring.subScores.guestImpact,
                        ),
                        _subScoreRow(
                          'Time sensitivity',
                          scoring.subScores.timeSensitivity,
                        ),
                        _subScoreRow(
                          'Operational complexity',
                          scoring.subScores.operationalComplexity,
                        ),
                        _subScoreRow(
                          'Failure risk',
                          scoring.subScores.failureRisk,
                        ),
                        _subScoreRow(
                          'Revenue / loyalty impact',
                          scoring.subScores.revenueLoyaltyImpact,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Rationale',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          scoring.rationale,
                          style: const TextStyle(fontSize: 14, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 12),

              // Owner / acknowledgement workflow
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Owner and workflow',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _workflowState(r),
                        style: const TextStyle(color: Colors.black54),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<OwnerDepartment?>(
                        initialValue: r.ownerDepartment,
                        decoration: const InputDecoration(
                          labelText: 'Owner',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          const DropdownMenuItem<OwnerDepartment?>(
                            value: null,
                            child: Text('Unassigned'),
                          ),
                          ...OwnerDepartment.values.map(
                            (d) => DropdownMenuItem<OwnerDepartment?>(
                              value: d,
                              child: Text(d.text),
                            ),
                          ),
                        ],
                        onChanged: fulfilled
                            ? null
                            : (owner) async {
                                await app.api.assignOwner(r.id, owner);
                              },
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              r.isAcknowledged
                                  ? 'Acknowledged at ${formatHHMMfromMs(r.acknowledgedAtSimMs!)}'
                                  : r.isAssigned
                                  ? 'Assigned to ${r.ownerDepartment!.text}. Acknowledge when work starts.'
                                  : 'Assign an owner before acknowledgement is possible.',
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                          ElevatedButton.icon(
                            onPressed: r.canAcknowledge && !r.isAcknowledged
                                ? () => app.api.acknowledge(r.id)
                                : null,
                            icon: const Icon(Icons.task_alt),
                            label: const Text('Acknowledge'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Schedule preview
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Notification schedule',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(_nextFireText(r, simNowMs)),
                      if (r.fires.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        ...r.fires.map((f) {
                          final fired = f.firedAtSimMs != null;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              children: [
                                Icon(
                                  fired ? Icons.check_circle : Icons.schedule,
                                  size: 16,
                                  color: fired ? Colors.green : Colors.grey,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '${formatHHMMfromMs(f.fireAtSimMs)} \u00b7 lead ${f.leadMinutes}m'
                                  '${fired ? " \u00b7 fired ${formatHHMMfromMs(f.firedAtSimMs!)}" : ""}',
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Action button
              SizedBox(
                height: 56,
                child: ElevatedButton.icon(
                  icon: Icon(fulfilled ? Icons.undo : Icons.check),
                  label: Text(
                    fulfilled
                        ? 'Unmark fulfilled'
                        : r.canFulfill
                        ? 'Mark fulfilled'
                        : r.isAssigned
                        ? 'Acknowledge before completing'
                        : 'Assign before completing',
                    style: const TextStyle(fontSize: 18),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: fulfilled
                        ? Colors.grey.shade300
                        : Colors.green.shade600,
                    foregroundColor: fulfilled ? Colors.black87 : Colors.white,
                  ),
                  onPressed: fulfilled || r.canFulfill
                      ? () async {
                          if (fulfilled) {
                            await app.api.unfulfill(r.id);
                          } else {
                            await app.api.fulfill(r.id);
                            if (context.mounted) Navigator.of(context).pop();
                          }
                        }
                      : null,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
