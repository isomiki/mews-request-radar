import 'dart:io';
import 'dart:convert';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'api_client.dart';

typedef OnNotificationTap = void Function(String requestId);

/// Background handler MUST be a top-level/static function for Firebase
/// Messaging to invoke it after the app is killed.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // No-op: when the user taps the OS notification, FCM launches the app and
  // we read the message via FirebaseMessaging.instance.getInitialMessage().
  // We keep this handler so background data messages don't crash.
}

class NotifService {
  static const _channelId = 'request_due';
  static const _channelName = 'Guest request reminders';
  static const _channelDescription =
      'Reminders to fulfil pre-arrival guest requests.';

  final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();

  final ApiClient api;
  OnNotificationTap? onTap;

  NotifService({required this.api, this.onTap});

  Future<void> init() async {
    if (!Platform.isAndroid) return; // iOS skipped per spec.

    // Initialize local notifications.
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);
    await _local.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (resp) {
        final id = _extractRequestId(resp.payload);
        if (id != null) onTap?.call(id);
      },
    );
    debugPrint('[notif] flutter_local_notifications initialized');

    // Create the notification channel explicitly so Android shows fired ones.
    final androidPlugin = _local
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: _channelDescription,
        importance: Importance.high,
      ),
    );

    // Request POST_NOTIFICATIONS on Android 13+.
    await FirebaseMessaging.instance.requestPermission(
      alert: true,
      announcement: false,
      badge: true,
      carPlay: false,
      criticalAlert: false,
      provisional: false,
      sound: true,
    );

    // Foreground handler: show a system notification anyway so the demo is
    // visually consistent with background-fired ones.
    FirebaseMessaging.onMessage.listen(_onForegroundMessage);

    // Tap on background notification while app is in memory.
    FirebaseMessaging.onMessageOpenedApp.listen(_onMessageOpenedApp);

    // App was launched from a notification (cold start).
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) {
      _onMessageOpenedApp(initial);
    }

    // Token registration (and refresh).
    final token = await FirebaseMessaging.instance.getToken();
    if (token != null) {
      try {
        await api.registerDevice(token);
      } catch (e) {
        debugPrint('[notif] device register failed: $e');
      }
    }
    FirebaseMessaging.instance.onTokenRefresh.listen((t) async {
      try {
        await api.registerDevice(t);
      } catch (_) {}
    });
  }

  void _onForegroundMessage(RemoteMessage msg) {
    debugPrint('[notif] foreground msg received: ${msg.messageId}');
    debugPrint('[notif] notification: ${msg.notification?.title}');
    debugPrint('[notif] data: ${msg.data}');
    final notif = msg.notification;
    final title = notif?.title ?? msg.data['title']?.toString();
    final body = notif?.body ?? msg.data['body']?.toString();
    final requestId = msg.data['request_id']?.toString();
    if (title == null && body == null) {
      debugPrint('[notif] skipping: no title/body');
      return;
    }
    debugPrint('[notif] showing local notification: $title');
    _local.show(
      id:
          (msg.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch) &
          0x7fffffff,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      payload: requestId == null ? null : jsonEncode({'request_id': requestId}),
    );
  }

  void _onMessageOpenedApp(RemoteMessage msg) {
    final id = msg.data['request_id']?.toString();
    if (id != null) onTap?.call(id);
  }

  String? _extractRequestId(String? payload) {
    if (payload == null) return null;
    try {
      final m = jsonDecode(payload);
      if (m is Map && m['request_id'] is String) {
        return m['request_id'] as String;
      }
    } catch (_) {}
    return null;
  }
}
