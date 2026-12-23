import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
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

  // Getter y no campo: en el modo simulado (Windows) no hay Firebase y
  // FirebaseMessaging.instance lanzaría ya al crear el servicio.
  //
  // firebase_messaging 17 marca getToken/onTokenRefresh/deleteToken como
  // obsoletos en favor de register()/onRegistered/unregister(), que piden
  // un opt-in (firebase_messaging_installation_id_enabled en el manifest).
  // Siguen funcionando mientras no se active: el opt-in los anula del todo
  // y register() da el FID, no el token FCM, así que migrar exige cambiar
  // también functions/index.js (envía a los fcmTokens guardados) y probarlo
  // en un móvil real (deuda de la Fase 7.7).
  FirebaseMessaging get _firebaseMessaging => FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotificationsPlugin = FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  // En web harían falta un service worker y una clave VAPID (pendiente)
  bool get _unavailable => useMockData || kIsWeb;

  Future<void> init() async {
    if (_initialized || _unavailable) return;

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
  // Token de este dispositivo ya guardado: al renovarse se sustituye en la
  // lista del usuario y al cerrar sesión se quita solo este.
  String? _currentToken;

  /// Añade el token FCM del dispositivo a la lista del usuario y se suscribe a
  /// sus renovaciones. Necesario para que las Cloud Functions sepan a dónde
  /// enviar los avisos. No hace nada en modo simulación.
  Future<void> registerDeviceForUser(String uid) async {
    if (_unavailable) return;
    try {
      // ignore: deprecated_member_use (ver la nota de FirebaseMessaging arriba)
      final token = await _firebaseMessaging.getToken();
      if (token != null) {
        await DatabaseService().saveFcmToken(uid, token);
        _currentToken = token;
      }
      // Cancelar la suscripción anterior: sin esto, tras un cambio de cuenta
      // una renovación de token se escribiría en el doc de AMBOS usuarios.
      await _tokenRefreshSub?.cancel();
      // ignore: deprecated_member_use (ver la nota de FirebaseMessaging arriba)
      _tokenRefreshSub = _firebaseMessaging.onTokenRefresh.listen((newToken) {
        final previous = _currentToken;
        _currentToken = newToken;
        DatabaseService()
            .saveFcmToken(uid, newToken, replaces: previous)
            .catchError((Object e) => debugPrint('Error al renovar el token FCM: $e'));
      });
    } catch (e) {
      debugPrint('Error al registrar el token FCM: $e');
    }
  }

  /// Al cerrar sesión (o borrar la cuenta): quita el token de este dispositivo
  /// de la lista del usuario y lo invalida, para que el móvil deje de recibir
  /// los avisos (incluido contenido del chat) de la cuenta antigua.
  Future<void> unregisterDeviceForUser(String uid) async {
    if (_unavailable) return;
    try {
      await _tokenRefreshSub?.cancel();
      _tokenRefreshSub = null;
      // Sin sesión no se pintan pushes en primer plano; el próximo login
      // vuelve a pasar por init() y se suscribe de nuevo.
      await _foregroundSub?.cancel();
      _foregroundSub = null;
      _initialized = false;
      // ignore: deprecated_member_use (ver la nota de FirebaseMessaging arriba)
      final token = _currentToken ?? await _firebaseMessaging.getToken();
      _currentToken = null;
      if (token != null) {
        await DatabaseService().clearFcmToken(uid, token);
      }
      // ignore: deprecated_member_use (ver la nota de FirebaseMessaging arriba)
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
    // ignore: deprecated_member_use (ver la nota de FirebaseMessaging arriba)
    return await _firebaseMessaging.getToken();
  }
}
