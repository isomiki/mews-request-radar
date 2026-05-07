import 'package:flutter/foundation.dart';
import '../models/request.dart';
import '../services/api_client.dart';
import '../services/sse_client.dart';

/// Single source of truth for the UI. Holds requests, sim state, connection
/// status. Mutations go through the ApiClient and reconcile via SSE events.
class AppState extends ChangeNotifier {
  final ApiClient api;
  late final SseClient _sse;

  final Map<String, GuestRequest> _requests = {};
  SimState? _sim;
  bool _connected = false;
  String? _connectionError;

  /// Notification fires that occurred while the app was running. Most recent
  /// first. Useful for the demo as visual feedback of "what just happened".
  /// Capped to 50.
  final List<NotifFireEvent> _recentFires = [];

  /// Pending one-shot navigation request id (e.g., from a notification tap).
  String? _pendingNavRequestId;

  AppState({ApiClient? api}) : api = api ?? ApiClient() {
    _sse = SseClient(
      baseUrl: this.api.baseUrl,
      onEvent: _onSseEvent,
      onConnectionChange: (c) {
        _connected = c;
        if (c) _connectionError = null;
        notifyListeners();
      },
      onError: (e) {
        _connectionError = e.toString();
        notifyListeners();
      },
    );
  }

  // --- Getters ---
  List<GuestRequest> get requests => _requests.values.toList(growable: false);
  GuestRequest? requestById(String id) => _requests[id];
  SimState? get sim => _sim;
  bool get connected => _connected;
  String? get connectionError => _connectionError;
  List<NotifFireEvent> get recentFires => List.unmodifiable(_recentFires);

  String? consumePendingNav() {
    final id = _pendingNavRequestId;
    _pendingNavRequestId = null;
    return id;
  }

  void requestNavigateTo(String requestId) {
    _pendingNavRequestId = requestId;
    notifyListeners();
  }

  // --- Lifecycle ---
  Future<void> start() async {
    await _sse.start();
    // Bootstrap initial state in parallel.
    try {
      final list = await api.listRequests(includeFulfilled: true);
      _requests.clear();
      for (final r in list) {
        _requests[r.id] = r;
      }
      _sim = await api.getSimState();
      _connectionError = null;
      notifyListeners();
    } catch (e) {
      _connectionError = e.toString();
      notifyListeners();
    }
  }

  Future<void> stop() async {
    await _sse.stop();
  }

  /// Force a fresh refetch (used after admin actions).
  Future<void> refreshAll() async {
    final list = await api.listRequests(includeFulfilled: true);
    _requests
      ..clear()
      ..addEntries(list.map((r) => MapEntry(r.id, r)));
    _sim = await api.getSimState();
    notifyListeners();
  }

  // --- SSE event dispatch ---
  void _onSseEvent(String event, dynamic data) {
    switch (event) {
      case 'request:created':
      case 'request:updated':
        if (data is Map<String, dynamic>) {
          final r = GuestRequest.fromJson(data);
          _requests[r.id] = r;
          notifyListeners();
        }
        break;
      case 'request:deleted':
        if (data is Map<String, dynamic>) {
          final id = data['id'] as String?;
          if (id != null) {
            _requests.remove(id);
            notifyListeners();
          }
        }
        break;
      case 'sim:tick':
        if (data is Map<String, dynamic>) {
          _sim = SimState.fromJson(data);
          notifyListeners();
        }
        break;
      case 'notif:fired':
        if (data is Map<String, dynamic>) {
          final ev = NotifFireEvent.fromJson(data);
          _recentFires.insert(0, ev);
          while (_recentFires.length > 50) {
            _recentFires.removeLast();
          }
          notifyListeners();
        }
        break;
      case 'admin:reset':
        // backend will follow up with request:created events for re-seeded
        // scenarios; we just clear here.
        _requests.clear();
        _recentFires.clear();
        notifyListeners();
        break;
    }
  }
}

class NotifFireEvent {
  final String kind;
  final String requestId;
  final int leadMinutes;
  final int firedAtSimMs;

  NotifFireEvent({
    required this.kind,
    required this.requestId,
    required this.leadMinutes,
    required this.firedAtSimMs,
  });

  factory NotifFireEvent.fromJson(Map<String, dynamic> j) => NotifFireEvent(
    kind: j['kind'] as String? ?? 'schedule',
    requestId: j['requestId'] as String,
    leadMinutes: (j['leadMinutes'] as num).toInt(),
    firedAtSimMs: (j['firedAtSimMs'] as num).toInt(),
  );
}
