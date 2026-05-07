import 'package:flutter/material.dart';
import '../models/request.dart';
import '../utils/labels.dart';
import 'score_badge.dart';

class RequestRow extends StatelessWidget {
  final GuestRequest request;
  final int simNowMs;
  final VoidCallback onTap;
  final VoidCallback? onDelete;
  final VoidCallback? onRescore;

  const RequestRow({
    super.key,
    required this.request,
    required this.simNowMs,
    required this.onTap,
    this.onDelete,
    this.onRescore,
  });

  @override
  Widget build(BuildContext context) {
    final isFulfilled = request.status == RequestStatus.fulfilled;
    final overdue = !isFulfilled && simNowMs >= request.arrivalEpochMs;
    final pending = request.scoringState == ScoringState.pending;
    final failed = request.scoringState == ScoringState.failed;
    final workflow = request.status == RequestStatus.fulfilled
        ? 'Fulfilled'
        : !request.isAssigned
        ? 'Unassigned'
        : !request.isAcknowledged
        ? 'Assigned to ${request.ownerDepartment!.text}'
        : 'Acknowledged by ${request.ownerDepartment!.text}';
    final lifecycleStatus = lifecycleStatusLabel(request, simNowMs);

    final mainColor = isFulfilled ? Colors.grey : Colors.black87;

    return Dismissible(
      key: ValueKey('req-${request.id}'),
      direction: onDelete == null
          ? DismissDirection.none
          : DismissDirection.endToStart,
      background: Container(
        color: Colors.red,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      confirmDismiss: (_) async => onDelete != null,
      onDismissed: (_) => onDelete?.call(),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        title: Row(
          children: [
            ScoreBadge(
              score: request.scoring?.compositeScore,
              label: request.effectiveLabel,
              dim: isFulfilled,
            ),
            const SizedBox(width: 6),
            StatusBadge(status: lifecycleStatus, dim: isFulfilled),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Room ${request.room} \u00b7 ${request.arrivalToday}',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: mainColor,
                  decoration: isFulfilled ? TextDecoration.lineThrough : null,
                ),
              ),
            ),
            if (isFulfilled)
              const Icon(Icons.check_circle, color: Colors.green, size: 20),
            if (overdue && !isFulfilled)
              Container(
                margin: const EdgeInsets.only(left: 4),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.red.shade100,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.shade400),
                ),
                child: Text(
                  'OVERDUE',
                  style: TextStyle(
                    color: Colors.red.shade900,
                    fontWeight: FontWeight.bold,
                    fontSize: 10,
                  ),
                ),
              ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                snippet(request.text),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isFulfilled ? Colors.grey : Colors.black54,
                  decoration: isFulfilled ? TextDecoration.lineThrough : null,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  workflow,
                  style: TextStyle(
                    color: request.isAcknowledged
                        ? Colors.blueGrey.shade700
                        : request.isAssigned
                        ? Colors.indigo.shade700
                        : Colors.deepOrange.shade700,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ),
              if (pending)
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Text(
                    'Scoring\u2026',
                    style: TextStyle(
                      fontStyle: FontStyle.italic,
                      color: Colors.grey,
                      fontSize: 12,
                    ),
                  ),
                ),
              if (failed && onRescore != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ElevatedButton.icon(
                      onPressed: onRescore,
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('Retry scoring'),
                      style: ElevatedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        backgroundColor: Colors.amber.shade100,
                        foregroundColor: Colors.amber.shade900,
                        elevation: 0,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
