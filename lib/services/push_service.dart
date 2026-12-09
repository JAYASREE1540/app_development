import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../screens/journey/responder_map_screen.dart';
import 'api_service.dart';


/// Handles messages that arrive while the app is terminated or backgrounded.
///
/// This MUST be a top-level function — not a method, not a closure. Android
/// spins up a separate Dart isolate to run it, and that isolate can only find
/// top-level entry points.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  // Android already draws the notification banner for us here. Only add work
  // if you need to persist something. Don't touch UI — there isn't one.
  debugPrint('Background message: ${message.messageId}');
}

class PushService {
  static final _messaging = FirebaseMessaging.instance;
  static final _local = FlutterLocalNotificationsPlugin();

  /// Must match the channel id declared in AndroidManifest.xml.
  static const _channel = AndroidNotificationChannel(
    'marg_sos_channel',
    'Safety alerts',
    description: 'SOS alerts from your guardians and hazard warnings.',
    importance: Importance.max, // heads-up banner, not a quiet shade entry
    playSound: true,
    enableVibration: true,
  );

  /// Set from main.dart so notification taps can navigate.
  static GlobalKey<NavigatorState>? navigatorKey;

  static String? _token;
  static String? get token => _token;

  static Future<void> initialize() async {
    if (kIsWeb) return;
    await _setUpLocalNotifications();
    await _requestPermission();
    await _refreshToken();
    _attachListeners();
  }

  // -------------------------------------------------------------- local
  static Future<void> _setUpLocalNotifications() async {
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );

    await _local.initialize(
      settings,
      onDidReceiveNotificationResponse: (response) {
        debugPrint('Notification tapped: ${response.payload}');
        _routeFromPayload(response.payload);
      },
    );

    // Creating the channel is what makes alerts arrive as a banner. Android
    // ignores importance set at send time if the channel doesn't exist.
    await _local
        .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(_channel);
  }

  // --------------------------------------------------------- permission
  static Future<bool> _requestPermission() async {
    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    final granted =
        settings.authorizationStatus == AuthorizationStatus.authorized ||
            settings.authorizationStatus == AuthorizationStatus.provisional;

    debugPrint(granted
        ? 'Notification permission granted'
        : 'Notification permission declined');

    return granted;
  }

  // -------------------------------------------------------------- token
  static Future<void> _refreshToken() async {
    try {
      _token = await _messaging.getToken();
      debugPrint('════════════════════════════════════════');
      debugPrint('FCM TOKEN: $_token');
      debugPrint('════════════════════════════════════════');
      await _uploadToken();
    } catch (e) {
      debugPrint('Could not get FCM token: $e');
    }
  }

  /// Sends the token to Flask so it can be pushed to.
  ///
  /// Only works once signed in. Before login the token is held in memory and
  /// passed along with the signup/login request instead.
  static Future<void> _uploadToken() async {
    if (_token == null) return;
    if (!ApiService.isAuthenticated) {
      debugPrint('Not signed in yet — token will go with login.');
      return;
    }
    await ApiService.uploadFcmToken(_token!);
  }

  // ---------------------------------------------------------- listeners
  static void _attachListeners() {
    // Fires when Firebase rotates the token (reinstall, restore, cache clear).
    _messaging.onTokenRefresh.listen((t) {
      _token = t;
      debugPrint('FCM token rotated');
      _uploadToken();
    });

    // App open and on screen. Firebase does NOT draw a banner here — that's
    // deliberate, and it's why flutter_local_notifications is needed.
    FirebaseMessaging.onMessage.listen((message) {
      debugPrint('Foreground message: ${message.data}');
      _showLocal(message);
    });

    // App backgrounded, user tapped the notification.
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      debugPrint('Opened from notification: ${message.data}');
      _route(message.data);
    });

    // App was fully closed and launched by tapping the notification.
    _messaging.getInitialMessage().then((message) {
      if (message != null) {
        debugPrint('Launched from notification: ${message.data}');
        // Delay so the navigator exists before we push onto it.
        Future.delayed(
          const Duration(milliseconds: 900),
              () => _route(message.data),
        );
      }
    });
  }

  static Future<void> _showLocal(RemoteMessage message) async {
    final n = message.notification;
    if (n == null) return;

    final isSos = message.data['type'] == 'sos';

    await _local.show(
      message.hashCode,
      n.title,
      n.body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.max,
          priority: Priority.high,
          // An SOS should override silent mode and stay until acknowledged.
          ongoing: isSos,
          category: isSos
              ? AndroidNotificationCategory.alarm
              : AndroidNotificationCategory.message,
          color: isSos ? const Color(0xFFE5484D) : const Color(0xFF1FB57A),
          icon: '@mipmap/ic_launcher',
        ),
      ),
      payload: '${message.data['type']}|${message.data['alert_id'] ?? ''}',
    );
  }

  // ------------------------------------------------------------ routing
  static void _route(Map<String, dynamic> data) {
    final nav = navigatorKey?.currentState;
    if (nav == null) return;

    switch (data['type']) {
      case 'sos':
      // Open the responder map for this specific alert, not the guardian's
      // own SOS screen — they need to see where the other person is.
        final id = int.tryParse('${data['alert_id']}');
        if (id != null) {
          nav.push(MaterialPageRoute(
            builder: (_) => ResponderMapScreen(alertId: id),
          ));
        } else {
          nav.pushNamed('/sos');
        }
        break;
      case 'sos_resolved':
      // Nothing to open — the banner already said they're safe.
        break;
      case 'hazard':
        nav.pushNamed('/report');
        break;
      default:
        nav.pushNamed('/home');
    }
  }

  static void _routeFromPayload(String? payload) {
    if (payload == null) return;
    final parts = payload.split('|');
    _route({
      'type': parts.first,
      if (parts.length > 1) 'alert_id': parts[1],
    });
  }
}