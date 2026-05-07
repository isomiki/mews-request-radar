import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/request.dart';
import '../state/app_state.dart';
import '../widgets/request_row.dart';
import 'request_detail_screen.dart';

class RequestsScreen extends StatefulWidget {
  const RequestsScreen({super.key});

  @override
  State<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends State<RequestsScreen> {
  bool _showFulfilled = false;

  // Sort: UNSCORED & FAILED pinned at top, then composite_score desc, then
  // arrivalEpochMs asc.
  int _sort(GuestRequest a, GuestRequest b) {
    int rank(GuestRequest r) {
      // 0 = pinned (unscored or failed, still active)
      if (r.status == RequestStatus.active &&
          (r.scoringState == ScoringState.pending ||
              r.scoringState == ScoringState.failed)) {
        return 0;
      }
      return 1;
    }

    final ra = rank(a);
    final rb = rank(b);
    if (ra != rb) return ra - rb;
    // Within scored bucket: composite desc.
    final sa = a.scoring?.compositeScore ?? -1;
    final sb = b.scoring?.compositeScore ?? -1;
    if (sa != sb) return sb - sa;
    return a.arrivalEpochMs.compareTo(b.arrivalEpochMs);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppState>(
      builder: (context, app, _) {
        final all = app.requests;
        final filtered =
            all
                .where(
                  (r) => _showFulfilled
                      ? r.status == RequestStatus.fulfilled
                      : r.status == RequestStatus.active,
                )
                .toList()
              ..sort(_sort);
        final simNowMs =
            app.sim?.simNowMs ?? DateTime.now().millisecondsSinceEpoch;

        return Scaffold(
          appBar: AppBar(
            title: Text(_showFulfilled ? 'Fulfilled' : 'Requests'),
            actions: [
              IconButton(
                tooltip: _showFulfilled ? 'Show active' : 'Show fulfilled',
                icon: Icon(_showFulfilled ? Icons.list : Icons.check_circle),
                onPressed: () =>
                    setState(() => _showFulfilled = !_showFulfilled),
              ),
            ],
          ),
          body: Column(
            children: [
              if (!app.connected)
                Container(
                  color: Colors.orange.shade100,
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    app.connectionError == null
                        ? 'Reconnecting to backend\u2026'
                        : 'Backend unreachable: ${app.connectionError}',
                    style: TextStyle(color: Colors.orange.shade900),
                  ),
                ),
              if (filtered.isEmpty)
                Expanded(
                  child: Center(
                    child: Text(
                      _showFulfilled
                          ? 'No fulfilled requests yet.'
                          : 'No active requests. Add one in Simulation.',
                      style: const TextStyle(color: Colors.grey),
                    ),
                  ),
                )
              else
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: app.refreshAll,
                    child: ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, indent: 16, endIndent: 16),
                      itemBuilder: (context, i) {
                        final r = filtered[i];
                        return RequestRow(
                          request: r,
                          simNowMs: simNowMs,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => RequestDetailScreen(id: r.id),
                            ),
                          ),
                          onDelete: () => app.api.deleteRequest(r.id),
                          onRescore: r.scoringState == ScoringState.failed
                              ? () => app.api.rescore(r.id)
                              : null,
                        );
                      },
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
