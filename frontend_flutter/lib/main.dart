import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'app.dart';
import 'services/notif_service.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Firebase init: only on Android. iOS is intentionally unconfigured.
  bool firebaseUp = false;
  if (Platform.isAndroid) {
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      firebaseUp = true;
    } catch (e) {
      debugPrint('[firebase] init failed: $e');
    }
  }

  final appState = AppState();
  await appState.start();

  if (firebaseUp) {
    final notif = NotifService(
      api: appState.api,
      onTap: (requestId) => appState.requestNavigateTo(requestId),
    );
    await notif.init();
  }

  runApp(
    ChangeNotifierProvider<AppState>.value(value: appState, child: const App()),
  );
}
