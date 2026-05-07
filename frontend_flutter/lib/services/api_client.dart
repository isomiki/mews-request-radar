import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config.dart';
import '../models/request.dart';

class ApiException implements Exception {
  final int statusCode;
  final String message;
  ApiException(this.statusCode, this.message);
  @override
  String toString() => 'ApiException($statusCode): $message';
}

class ApiClient {
  final String baseUrl;
  final http.Client _http;

  ApiClient({String? baseUrl, http.Client? client})
    : baseUrl = baseUrl ?? AppConfig.apiBaseUrl,
      _http = client ?? http.Client();

  Uri _u(String path, [Map<String, String>? q]) =>
      Uri.parse(baseUrl + path).replace(queryParameters: q);

  Future<Map<String, dynamic>> _decode(http.Response r) async {
    if (r.statusCode >= 200 && r.statusCode < 300) {
      final body = r.body.isEmpty ? '{}' : r.body;
      return jsonDecode(body) as Map<String, dynamic>;
    }
    throw ApiException(r.statusCode, r.body);
  }

  // --- Requests ---
  Future<List<GuestRequest>> listRequests({
    bool includeFulfilled = false,
  }) async {
    final r = await _http.get(
      _u('/requests', {'include_fulfilled': includeFulfilled.toString()}),
    );
    if (r.statusCode < 200 || r.statusCode >= 300) {
      throw ApiException(r.statusCode, r.body);
    }
    final list = jsonDecode(r.body) as List<dynamic>;
    return list
        .map((e) => GuestRequest.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<GuestRequest> getRequest(String id) async {
    final r = await _http.get(_u('/requests/$id'));
    return GuestRequest.fromJson(await _decode(r));
  }

  Future<GuestRequest> createRequest({
    required String room,
    required String arrivalToday,
    required String text,
  }) async {
    final r = await _http.post(
      _u('/requests'),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({
        'room': room,
        'arrival_today': arrivalToday,
        'text': text,
      }),
    );
    return GuestRequest.fromJson(await _decode(r));
  }

  Future<GuestRequest> fulfill(String id) async {
    final r = await _http.post(_u('/requests/$id/fulfill'));
    return GuestRequest.fromJson(await _decode(r));
  }

  Future<GuestRequest> unfulfill(String id) async {
    final r = await _http.post(_u('/requests/$id/unfulfill'));
    return GuestRequest.fromJson(await _decode(r));
  }

  Future<GuestRequest> assignOwner(String id, OwnerDepartment? owner) async {
    final r = await _http.post(
      _u('/requests/$id/assign'),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({'owner_department': owner?.text}),
    );
    return GuestRequest.fromJson(await _decode(r));
  }

  Future<GuestRequest> acknowledge(String id) async {
    final r = await _http.post(_u('/requests/$id/acknowledge'));
    return GuestRequest.fromJson(await _decode(r));
  }

  Future<GuestRequest> rescore(String id) async {
    final r = await _http.post(_u('/requests/$id/rescore'));
    return GuestRequest.fromJson(await _decode(r));
  }

  Future<void> deleteRequest(String id) async {
    final r = await _http.delete(_u('/requests/$id'));
    await _decode(r);
  }

  // --- Sim ---
  Future<SimState> getSimState() async {
    final r = await _http.get(_u('/sim/state'));
    return SimState.fromJson(await _decode(r));
  }

  Future<SimState> setSimTime(String hhmm) async {
    final r = await _http.post(
      _u('/sim/time'),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({'hhmm': hhmm}),
    );
    return SimState.fromJson(await _decode(r));
  }

  Future<SimState> simPlay() async {
    final r = await _http.post(_u('/sim/play'));
    return SimState.fromJson(await _decode(r));
  }

  Future<SimState> simPause() async {
    final r = await _http.post(_u('/sim/pause'));
    return SimState.fromJson(await _decode(r));
  }

  // --- Devices ---
  Future<void> registerDevice(String fcmToken) async {
    final r = await _http.post(
      _u('/devices'),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({'fcm_token': fcmToken}),
    );
    await _decode(r);
  }

  // --- Admin ---
  Future<void> resetAll() async {
    final r = await _http.post(_u('/admin/reset'));
    await _decode(r);
  }

  Future<void> reseed() async {
    final r = await _http.post(_u('/admin/seed'));
    await _decode(r);
  }
}
