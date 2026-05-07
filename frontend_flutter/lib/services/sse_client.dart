import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config.dart';

typedef SseHandler = void Function(String event, dynamic data);

/// Minimal SSE client tailored to our backend's event format. Auto-reconnects
/// with backoff. Single subscriber.
class SseClient {
  final String baseUrl;
  final SseHandler onEvent;
  final void Function(Object error)? onError;
  final void Function(bool connected)? onConnectionChange;

  http.Client? _httpClient;
  StreamSubscription<String>? _sub;
  bool _stopped = false;
  int _backoffMs = 500;
  Timer? _retryTimer;

  SseClient({
    String? baseUrl,
    required this.onEvent,
    this.onError,
    this.onConnectionChange,
  }) : baseUrl = baseUrl ?? AppConfig.apiBaseUrl;

  Future<void> start() async {
    _stopped = false;
    await _connect();
  }

  Future<void> stop() async {
    _stopped = true;
    _retryTimer?.cancel();
    await _sub?.cancel();
    _sub = null;
    _httpClient?.close();
    _httpClient = null;
  }

  Future<void> _connect() async {
    if (_stopped) return;
    try {
      _httpClient = http.Client();
      final req = http.Request('GET', Uri.parse('$baseUrl/events'));
      req.headers['Accept'] = 'text/event-stream';
      req.headers['Cache-Control'] = 'no-cache';
      final resp = await _httpClient!.send(req);
      if (resp.statusCode != 200) {
        throw StateError('SSE non-200: ${resp.statusCode}');
      }
      onConnectionChange?.call(true);
      _backoffMs = 500;

      String currentEvent = 'message';
      final dataBuffer = StringBuffer();

      _sub = resp.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            (line) {
              if (line.isEmpty) {
                // dispatch
                final raw = dataBuffer.toString();
                dataBuffer.clear();
                final event = currentEvent;
                currentEvent = 'message';
                if (raw.isEmpty) return;
                dynamic parsed;
                try {
                  parsed = jsonDecode(raw);
                } catch (_) {
                  parsed = raw;
                }
                onEvent(event, parsed);
                return;
              }
              if (line.startsWith(':')) return; // comment / heartbeat
              if (line.startsWith('event:')) {
                currentEvent = line.substring(6).trim();
              } else if (line.startsWith('data:')) {
                if (dataBuffer.isNotEmpty) dataBuffer.write('\n');
                dataBuffer.write(line.substring(5).trimLeft());
              }
            },
            onError: (e) {
              onError?.call(e);
              _scheduleReconnect();
            },
            onDone: _scheduleReconnect,
            cancelOnError: true,
          );
    } catch (e) {
      onError?.call(e);
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    onConnectionChange?.call(false);
    _sub?.cancel();
    _sub = null;
    _httpClient?.close();
    _httpClient = null;
    if (_stopped) return;
    _retryTimer?.cancel();
    _retryTimer = Timer(Duration(milliseconds: _backoffMs), _connect);
    _backoffMs = (_backoffMs * 2).clamp(500, 10000);
  }
}
