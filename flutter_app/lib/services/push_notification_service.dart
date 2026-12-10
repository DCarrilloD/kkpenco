import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/material.dart';

import '../firebase_options.dart';
import 'auth_service.dart'; // Para useMockData
import 'database_service.dart';

/// Handler de mensajes en segundo plano. Debe ser una función de nivel superior
/// con @pragma('vm:entry-point') y registrarse en main() con
/// FirebaseMessaging.onBackgroundMessage antes de runApp. Los mensajes con
/// bloque `notification` los pinta el sistema operativo automáticamente; aquí
/// solo garantizamos que Firebase esté inicializado en el isolate de background.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (_) {
    // Ya inicializado en este isolate.
  }
  debugPrint('Mensaje push en segundo plano: ${message.messageId}');
}

class PushNotificationService {
  static final PushNotificationService _instance = PushNotificationService._internal();
  factory PushNotificationService() => _instance;
  PushNotificationService._internal();

  final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotificationsPlugin = FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  Future<void> init() async {
    if (_initialized || useMockData) return;

    // Solicitar permisos en iOS y Android 13+
    NotificationSettings settings = await _firebaseMessaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    if (settings.authorizationStatus == AuthorizationStatus.authorized) {
      debugPrint('Permiso de notificaciones concedido');
    } else {
      debugPrint('Permiso de notificaciones denegado o pendiente');
    }

    // Configurar notificaciones locales (para mostrarlas en primer plano)
    const AndroidInitializationSettings initializationSettingsAndroid = AndroidInitializationSettings('@mipmap/ic_launcher');
    const DarwinInitializationSettings initializationSettingsIOS = DarwinInitializationSettings();
    const InitializationSettings initializationSettings = InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsIOS,
    );
    await _localNotificationsPlugin.initialize(
      settings: initializationSettings,
    );

    // Escuchar mensajes en primer plano (el SO no los muestra solo). Se guarda
    // la suscripción para cancelarla al cerrar sesión.
    await _foregroundSub?.cancel();
    _foregroundSub = FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      final notification = message.notification;
      if (notification != null) {
        _showLocalNotification(notification.title, notification.body);
      }
    });

    _initialized = true;
  }

  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;

  /// Guarda el token FCM del dispositivo en el doc del usuario y se suscribe a
  /// sus renovaciones. Necesario para que las Cloud Functions sepan a dónde
  /// enviar los avisos. No hace nada en modo simulación.
  Future<void> registerDeviceForUser(String uid) async {
    if (useMockData) return;
    try {
      final token = await _firebaseMessaging.getToken();
      if (token != null) {
        await DatabaseService().saveFcmToken(uid, token);
      }
      // Cancelar la suscripción anterior: sin esto, tras un cambio de cuenta
      // una renovación de token se escribiría en el doc de AMBOS usuarios.
      await _tokenRefreshSub?.cancel();
      _tokenRefreshSub = _firebaseMessaging.onTokenRefresh.listen((newToken) {
        DatabaseService().saveFcmToken(uid, newToken);
      });
    } catch (e) {
      debugPrint('Error al registrar el token FCM: $e');
    }
  }

  /// Al cerrar sesión (o borrar la cuenta): borra el token del doc del usuario
  /// e invalida el token del dispositivo, para que el móvil deje de recibir
  /// los avisos (incluido contenido del chat) de la cuenta antigua.
  Future<void> unregisterDeviceForUser(String uid) async {
    if (useMockData) return;
    try {
      await _tokenRefreshSub?.cancel();
      _tokenRefreshSub = null;
      // Sin sesión no se pintan pushes en primer plano; el próximo login
      // vuelve a pasar por init() y se suscribe de nuevo.
      await _foregroundSub?.cancel();
      _foregroundSub = null;
      _initialized = false;
      await DatabaseService().clearFcmToken(uid);
      await _firebaseMessaging.deleteToken();
    } catch (e) {
      debugPrint('Error al des-registrar el token FCM: $e');
    }
  }

  Future<void> _showLocalNotification(String? title, String? body) async {
    const AndroidNotificationDetails androidPlatformChannelSpecifics = AndroidNotificationDetails(
      'kkpenco_channel_id',
      'KKpenco Notifications',
      importance: Importance.max,
      priority: Priority.high,
      showWhen: true,
      color: Color(0xFF5D4037),
    );
    const NotificationDetails platformChannelSpecifics = NotificationDetails(android: androidPlatformChannelSpecifics);

    await _localNotificationsPlugin.show(
      id: DateTime.now().millisecondsSinceEpoch ~/ 1000 % 2147483647,
      title: title ?? 'KKpenco',
      body: body,
      notificationDetails: platformChannelSpecifics,
    );
  }

  Future<String?> getToken() async {
    return await _firebaseMessaging.getToken();
  }
}
