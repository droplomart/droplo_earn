import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'api.dart';

/// Background/terminated push handler. Must be top-level.
/// The system shows the notification itself; nothing to do here,
/// but registering this handler is required by firebase_messaging.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {
    // No Firebase config in this build: ignore silently.
  }
}

class PushMessage {
  PushMessage(this.title, this.body, this.type);
  final String title;
  final String body;
  final String type;
}

/// Firebase push, fully guarded: if google-services.json is missing
/// from the build, or Play services is unavailable (emulator), every
/// call fails quietly and the app runs normally with inbox only.
class Push {
  Push._();
  static final Push I = Push._();

  bool _ready = false;
  bool get ready => _ready;

  /// Foreground pushes arrive here; main.dart shows a snackbar.
  final ValueNotifier<PushMessage?> foreground = ValueNotifier<PushMessage?>(null);

  /// Set by main.dart: open the Notifications screen.
  void Function()? onOpenNotifications;

  /// Unread inbox count for the Home bell badge.
  final ValueNotifier<int> unread = ValueNotifier<int>(0);

  Future<void> init() async {
    try {
      await Firebase.initializeApp().timeout(const Duration(seconds: 5));
      FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
      _ready = true;
    } catch (_) {
      _ready = false; // no config / no Play services: inbox-only mode
      return;
    }

    try {
      FirebaseMessaging.onMessage.listen((message) {
        final n = message.notification;
        final title = n?.title ?? message.data['title']?.toString() ?? 'DROPLO EARN';
        final body = n?.body ?? message.data['body']?.toString() ?? '';
        foreground.value = PushMessage(title, body, message.data['type']?.toString() ?? 'info');
        refreshUnread();
      });
      FirebaseMessaging.onMessageOpenedApp.listen((_) => onOpenNotifications?.call());
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) {
        // App was opened by tapping a push; open inbox after first frame.
        Future.delayed(const Duration(milliseconds: 600), () => onOpenNotifications?.call());
      }
      FirebaseMessaging.instance.onTokenRefresh.listen((token) {
        if (Api.I.hasToken) _register(token);
      });
    } catch (_) {
      // Listener setup failed: push off, app unaffected.
    }
  }

  /// Ask permission, subscribe to the broadcast topic and register the
  /// device token. Call after login (HomeShell), never on splash.
  Future<void> syncAfterLogin() async {
    refreshUnread();
    if (!_ready || !Api.I.hasToken) return;
    try {
      await FirebaseMessaging.instance.requestPermission(alert: true, badge: true, sound: true);
      await FirebaseMessaging.instance.subscribeToTopic('all_users');
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) await _register(token);
    } catch (_) {
      // Permission denied or Play services missing: inbox still works.
    }
  }

  Future<void> _register(String token) async {
    try {
      await Api.I.registerFcmToken(token);
    } catch (_) {
      // Server unreachable: next login or token refresh retries.
    }
  }

  Future<void> refreshUnread() async {
    if (!Api.I.hasToken) {
      unread.value = 0;
      return;
    }
    try {
      final page = await Api.I.notifications();
      unread.value = page.unread;
    } catch (_) {
      // Keep the last known count.
    }
  }
}
