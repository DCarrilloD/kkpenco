import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:home_widget/home_widget.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';

import 'firebase_options.dart';
import 'models/app_user.dart';
import 'models/event.dart';
import 'services/auth_service.dart';
import 'services/database_service.dart';
import 'services/push_notification_service.dart';
import 'services/connectivity_service.dart';
import 'services/widget_data_service.dart';
import 'theme/app_theme.dart';
import 'screens/login_screen.dart';
import 'screens/terms_gate.dart';
import 'screens/tracker_screen.dart';
import 'screens/ranking_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/profile_screen.dart';

/// La app instalada de Android. En web no basta con [defaultTargetPlatform]: es
/// el sistema de quien abre la página, y allí no existen los plugins nativos.
bool get _isAndroidApp =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// App Check (SEG-1). Mientras no se active la aplicación en la consola
/// (Firebase → App Check) solo mide; después Firestore, Storage y Functions
/// rechazan las peticiones sin un token válido. En debug usa el proveedor de
/// depuración: su token sale en el log y hay que registrarlo en la consola.
Future<void> _activateAppCheck() async {
  if (!_isAndroidApp) return;
  try {
    await FirebaseAppCheck.instance.activate(
      providerAndroid: kDebugMode
          ? const AndroidDebugProvider()
          : const AndroidPlayIntegrityProvider(),
    );
  } catch (e) {
    debugPrint('No se pudo activar App Check: $e');
  }
}

@pragma('vm:entry-point')
Future<void> interactiveCallback(Uri? uri) async {
  if (uri == null) return;

  WidgetsFlutterBinding.ensureInitialized();

  // Inicialización segura de Firebase en segundo plano
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    // Si ya está inicializado
  }
  // Con la app cerrada este isolate arranca solo: sin App Check, sus
  // escrituras fallarían cuando se active la aplicación en la consola
  await _activateAppCheck();

  // Rutas de los widgets: kkpenco://express?consistency=X (botonera) y
  // kkpenco://mojona (botón 1x1 con armado en dos toques)
  if (uri.host == 'mojona') {
    await _handleMojonaTap();
  } else if (uri.host == 'express') {
    final consistencyStr = uri.queryParameters['consistency'];
    if (consistencyStr == null) return;
    await _quickAddFromWidget(consistencyStr);
  }
}

/// «La Mojona»: el primer toque arma el botón (borde ámbar, 5 s) y el segundo
/// dentro de la ventana registra una KK Normal. Evita registros por roce.
Future<void> _handleMojonaTap() async {
  final now = DateTime.now().millisecondsSinceEpoch;
  final armedRaw = await HomeWidget.getWidgetData<String>('mojonaArmedMillis');

  if (mojonaTapConfirms(armedMillisRaw: armedRaw, nowMillis: now)) {
    await HomeWidget.saveWidgetData<String>('mojonaArmedMillis', '');
    await HomeWidget.updateWidget(androidName: 'MojonaWidgetProvider');
    await _quickAddFromWidget('normal');
    return;
  }

  // Armar y re-renderizar; si nadie confirma, desarmar al expirar la ventana
  // (este isolate sigue vivo unos segundos sin problema).
  final armedValue = '$now';
  await HomeWidget.saveWidgetData<String>('mojonaArmedMillis', armedValue);
  await HomeWidget.updateWidget(androidName: 'MojonaWidgetProvider');
  await Future<void>.delayed(const Duration(milliseconds: 5500));
  final current = await HomeWidget.getWidgetData<String>('mojonaArmedMillis');
  if (current == armedValue) {
    await HomeWidget.saveWidgetData<String>('mojonaArmedMillis', '');
    await HomeWidget.updateWidget(androidName: 'MojonaWidgetProvider');
  }
}

/// Registro rápido desde cualquier widget, con guardia anti-doble-toque y
/// feedback real de resultado (éxito / sin conexión / sin sesión).
Future<void> _quickAddFromWidget(String consistencyStr) async {
  Consistency consistency;
  if (consistencyStr == 'normal') {
    consistency = Consistency.normal;
  } else if (consistencyStr == 'jurasica') {
    consistency = Consistency.jurasica;
  } else if (consistencyStr == 'espurruteo') {
    consistency = Consistency.espurruteo;
  } else if (consistencyStr == 'cabra') {
    consistency = Consistency.cabra;
  } else {
    return;
  }

  // Anti-doble-toque: dos toques nerviosos creaban dos KKs (y dos puntos en
  // el ranking). La guardia se arma ANTES de escribir nada.
  final now = DateTime.now().millisecondsSinceEpoch;
  final lastRaw = await HomeWidget.getWidgetData<String>('lastQuickAddMillis');
  if (shouldIgnoreQuickTap(lastAcceptedMillisRaw: lastRaw, nowMillis: now)) {
    return;
  }
  await HomeWidget.saveWidgetData<String>('lastQuickAddMillis', '$now');

  User? user = FirebaseAuth.instance.currentUser;
  // Timeout: sin él, un authStateChanges que nunca emite colgaría el isolate de
  // background del widget indefinidamente. La lógica pesada de logros ya se
  // eliminó de addEvent en 2.1 (contadores agregados en el batch).
  user ??= await FirebaseAuth.instance
      .authStateChanges()
      .first
      .timeout(const Duration(seconds: 10), onTimeout: () => null);
  if (user == null) {
    await WidgetDataService.saveLastStatus('nosession');
    await WidgetDataService.updateAllWidgets();
    await _showWidgetNotification(
      'Sesión necesaria 🔑',
      'Abre KKpenco e inicia sesión para registrar desde el widget.',
    );
    return;
  }

  final dbService = DatabaseService();
  const int durationSecs = 300; // 5 minutos por defecto
  const location = LocationTag.casa;
  const color = PoopColor.cafe;
  const int difficulty = 3;
  final double estimatedWeight = KKEvent.calculateWeight(
    consistency: consistency,
    durationSeconds: durationSecs,
    difficulty: difficulty,
  );

  final newEvent = KKEvent(
    id: '', // el ID real lo genera addEvent
    userId: user.uid,
    displayName: user.displayName,
    timestamp: DateTime.now(),
    duration: durationSecs,
    consistency: consistency,
    color: color,
    location: location,
    difficulty: difficulty,
    estimatedWeight: estimatedWeight,
    notes: 'Registro rápido desde Escritorio ⚡📱',
    latitude: null,
    longitude: null,
  );

  // Esperar el ack del servidor: este isolate de background muere al acabar
  // y una escritura solo encolada en local no se sincronizaría hasta abrir la
  // app. Con timeout: sin conexión, antes se colgaba y moría SIN avisar.
  try {
    await dbService
        .addEvent(newEvent, waitForServerAck: true)
        .timeout(const Duration(seconds: 12));
  } on TimeoutException {
    // La escritura queda en la persistencia local de Firestore y se
    // sincroniza al abrir la app; el usuario merece saberlo.
    await WidgetDataService.saveLastStatus('offline', lastPoop: DateTime.now());
    await WidgetDataService.updateAllWidgets();
    await _showWidgetNotification(
      'Sin conexión 📡',
      'Tu registro ($consistencyStr) se guardará al abrir la app.',
    );
    return;
  } catch (e) {
    debugPrint('Error en registro rápido desde widget: $e');
    await _showWidgetNotification(
      'No se pudo guardar 😢',
      'Inténtalo de nuevo o abre la app.',
    );
    return;
  }

  await _showWidgetNotification(
    '¡Registro añadido! 💩',
    'Tu registro rápido ($consistencyStr) se ha guardado con éxito.',
  );
  // Refrescar racha/contadores/ranking que pintan los widgets
  await WidgetDataService.refresh();
}

Future<void> _showWidgetNotification(String title, String body) async {
  try {
    final flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();
    // El recurso real es ic_launcher: '@mipmap/launcher_icon' no existe y la
    // inicialización fallaba en silencio, sin ninguna notificación del widget.
    const initializationSettingsAndroid = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initializationSettings = InitializationSettings(android: initializationSettingsAndroid);
    await flutterLocalNotificationsPlugin.initialize(settings: initializationSettings);

    const androidPlatformChannelSpecifics = AndroidNotificationDetails(
      'kkpenco_quick',
      'Registros Rápidos',
      channelDescription: 'Notificaciones de registros desde el widget',
      importance: Importance.max,
      priority: Priority.high,
    );
    const platformChannelSpecifics = NotificationDetails(android: androidPlatformChannelSpecifics);

    await flutterLocalNotificationsPlugin.show(
      id: DateTime.now().millisecond,
      title: title,
      body: body,
      notificationDetails: platformChannelSpecifics,
    );
  } catch (e) {
    debugPrint('Error showing notification: $e');
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (_isAndroidApp) {
    try {
      await FlutterDisplayMode.setLowRefreshRate(); // Forzar 60Hz por defecto para ahorrar batería
    } catch (e) {
      debugPrint('No se pudo establecer display mode: $e');
    }
  }

  // Registro del callback interactivo del Widget de Escritorio (solo Android e iOS)
  if (_isAndroidApp || (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS)) {
    await HomeWidget.registerInteractivityCallback(interactiveCallback);
  }

  // Windows no tiene configuración de Firebase: siempre modo simulación
  if (defaultTargetPlatform == TargetPlatform.windows && !kIsWeb) {
    useMockData = true;
    debugPrint("Plataforma Windows detectada. Activando Modo Simulación.");
  } else if (!await _initFirebase()) {
    if (kDebugMode) {
      // En desarrollo (p. ej. desktop sin config) se sigue con la simulación
      useMockData = true;
      debugPrint("Firebase no disponible en debug. Activando Modo Simulación.");
    } else {
      // En release NUNCA se cae a simulación: aceptaría cualquier login y lo
      // registrado se perdería. Se muestra un error con opción de reintentar.
      runApp(const FirebaseInitErrorApp());
      return;
    }
  }

  _startApp();
}

Future<bool> _initFirebase() async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    debugPrint("Firebase inicializado correctamente.");
    await _activateAppCheck();
    return true;
  } catch (e) {
    debugPrint("Error al inicializar Firebase: $e");
    return false;
  }
}

void _startApp() {
  // Registrar el handler de mensajes push en segundo plano. Debe hacerse
  // antes de runApp, y solo con Firebase disponible (Android, no simulación).
  if (_isAndroidApp && !useMockData) {
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    // Crashlytics: errores de Flutter y asíncronos no capturados. En debug no
    // se envía nada (solo se ven en consola).
    final crashlytics = FirebaseCrashlytics.instance;
    crashlytics.setCrashlyticsCollectionEnabled(!kDebugMode);
    FlutterError.onError = crashlytics.recordFlutterFatalError;
    PlatformDispatcher.instance.onError = (error, stack) {
      crashlytics.recordError(error, stack, fatal: true);
      return true;
    };
  }

  runApp(const KKpencoApp());
}

/// Pantalla que se muestra en release si Firebase no arranca.
class FirebaseInitErrorApp extends StatefulWidget {
  const FirebaseInitErrorApp({super.key});

  @override
  State<FirebaseInitErrorApp> createState() => _FirebaseInitErrorAppState();
}

class _FirebaseInitErrorAppState extends State<FirebaseInitErrorApp> {
  bool _retrying = false;

  Future<void> _retry() async {
    setState(() => _retrying = true);
    if (await _initFirebase()) {
      _startApp();
      return;
    }
    if (mounted) setState(() => _retrying = false);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_rounded, size: 64, color: Colors.grey),
                const SizedBox(height: 16),
                const Text(
                  'No se pudo conectar con KKpenco',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Comprueba tu conexión e inténtalo de nuevo.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 24),
                _retrying
                    ? const CircularProgressIndicator()
                    : ElevatedButton.icon(
                        onPressed: _retry,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Reintentar'),
                      ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class KKpencoApp extends StatelessWidget {
  const KKpencoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KKpenco 2026',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: const AuthWrapper(),
    );
  }
}

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    final authService = AuthService();

    return StreamBuilder<AppUser?>(
      stream: authService.userChanges,
      builder: (context, snapshot) {
        // En modo simulación o si la sesión ya está activa de forma síncrona
        final user = useMockData ? authService.currentUser : snapshot.data;

        if (useMockData || snapshot.connectionState == ConnectionState.active) {
          if (user == null) {
            return const LoginScreen();
          } else {
            return TermsGate(
              key: ValueKey(user.uid),
              uid: user.uid,
              child: const MainNavigationScreen(),
            );
          }
        }

        return const Scaffold(
          body: Center(
            child: CircularProgressIndicator(),
          ),
        );
      },
    );
  }
}

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> with SingleTickerProviderStateMixin {
  int _currentIndex = 0;
  late final AnimationController _tabTransitionController;
  late final CurvedAnimation _tabCurve;
  late final Animation<double> _tabOpacity;
  // La escala de partida depende del sentido del cambio (ver _switchTab)
  Animation<double> _tabScale = const AlwaysStoppedAnimation<double>(1.0);

  // Solo las pestañas visitadas se montan; una vez montadas, el IndexedStack
  // las mantiene vivas (estado y streams persisten entre cambios de pestaña).
  final Set<int> _builtTabs = {0};

  final List<Widget> _screens = const [
    TrackerScreen(),
    RankingScreen(),
    ChatScreen(),
    ProfileScreen(),
  ];

  StreamSubscription<Uri?>? _widgetClickSub;

  @override
  void initState() {
    super.initState();
    _tabTransitionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
      value: 1.0,
    );
    _tabCurve = CurvedAnimation(parent: _tabTransitionController, curve: Curves.easeOutCubic);
    _tabOpacity = Tween<double>(begin: 0.35, end: 1.0).animate(_tabCurve);
    // Con sesión activa: pedir permiso de notificaciones y registrar el token
    // FCM del dispositivo para que las Cloud Functions puedan enviar avisos.
    _setupPushNotifications();
    // Reconciliar el email de Firestore con el de Auth (un cambio de email se
    // confirma por enlace, quizá con la app cerrada; changeEmail ya no escribe
    // en Firestore por adelantado).
    AuthService().syncEmailWithFirestore();
    // Reconciliar displayName de Auth desde el username de Firestore: cubre
    // el caso de que updateDisplayName() no llegara a persistir en la caché
    // local (ver comentario en syncDisplayNameFromFirestore).
    AuthService().syncDisplayNameFromFirestore();
    // Publicar racha/contadores/ranking para los widgets de escritorio
    WidgetDataService.refresh();
    // Deep links de los widgets: kkpenco://open?tab=N[&trono=1] (tanto si la
    // app arranca desde el widget como si ya estaba abierta)
    if (!useMockData && _isAndroidApp) {
      HomeWidget.initiallyLaunchedFromHomeWidget().then(_handleWidgetLaunch);
      _widgetClickSub = HomeWidget.widgetClicked.listen(_handleWidgetLaunch);
    }
  }

  // Zoom 3D sutil (3 %) sobre la pestaña entrante: se acerca si se avanza
  // hacia la derecha y se aleja si se vuelve hacia la izquierda
  void _switchTab(int index) {
    final beginScale = index >= _currentIndex ? 1.03 : 0.97;
    setState(() {
      _currentIndex = index;
      _builtTabs.add(index);
      _tabScale = Tween<double>(begin: beginScale, end: 1.0).animate(_tabCurve);
    });
    _tabTransitionController.forward(from: 0.0);
  }

  void _handleWidgetLaunch(Uri? uri) {
    if (uri == null || !mounted || uri.host != 'open') return;

    final tab = int.tryParse(uri.queryParameters['tab'] ?? '');
    if (tab != null && tab >= 0 && tab < _screens.length && tab != _currentIndex) {
      _switchTab(tab);
    }

    // Widget «El Trono»: abrir con el cronómetro ya en marcha. El instante de
    // inicio es la llegada del intent (los PendingIntent de RemoteViews son
    // estáticos y no pueden llevar la hora del toque).
    if (uri.queryParameters['trono'] == '1') {
      TrackerScreen.tronoStartRequest.value = DateTime.now().millisecondsSinceEpoch;
    }
  }

  Future<void> _setupPushNotifications() async {
    if (useMockData) return;
    final uid = AuthService().currentUser?.uid;
    if (uid == null) return;
    final push = PushNotificationService();
    await push.init();
    await push.registerDeviceForUser(uid);
  }

  @override
  void dispose() {
    _widgetClickSub?.cancel();
    _tabCurve.dispose();
    _tabTransitionController.dispose();
    super.dispose();
  }

  Widget _buildNavItem({
    required int index,
    required String label,
    Widget? iconWidget,
    IconData? fallbackIcon,
  }) {
    final isSelected = _currentIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (_currentIndex == index) return;
          _switchTab(index);
        },
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: isSelected ? 1.0 : 0.4,
                child: AnimatedScale(
                  duration: const Duration(milliseconds: 200),
                  scale: isSelected ? 1.15 : 1.0,
                  child: iconWidget ?? Icon(
                    fallbackIcon,
                    size: 44,
                    color: isSelected ? Colors.brown[400] : Colors.grey[500],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  color: isSelected ? Colors.brown[300] : Colors.grey[600],
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          const _OfflineBanner(),
          Expanded(
            // REN-6: FadeTransition y ScaleTransition animan la capa sin
            // reconstruir nada en cada frame (antes, AnimatedBuilder + Opacity
            // + Transform.scale), y el RepaintBoundary evita repintar las
            // pantallas mientras cambia la escala. El IndexedStack mantiene las
            // pantallas montadas, así que cambiar de pestaña no re-suscribe
            // streams ni relee Firestore.
            child: FadeTransition(
              opacity: _tabOpacity,
              child: ScaleTransition(
                scale: _tabScale,
                child: RepaintBoundary(
                  child: IndexedStack(
                    index: _currentIndex,
                    children: [
                      for (int i = 0; i < _screens.length; i++)
                        _builtTabs.contains(i) ? _screens[i] : const SizedBox.shrink(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        padding: EdgeInsets.only(
          bottom: MediaQuery.paddingOf(context).bottom + 12,
          top: 12,
        ),
        decoration: const BoxDecoration(
          color: Color(0xFF181818),
          border: Border(
            top: BorderSide(
              color: Color(0xFF262626),
              width: 1.0,
            ),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildNavItem(
              index: 0,
              label: 'Tracker',
              iconWidget: Image.asset(
                'assets/2.png',
                width: 44,
                height: 44,
                fit: BoxFit.contain,
              ),
            ),
            _buildNavItem(
              index: 1,
              label: 'Ranking',
              iconWidget: Image.asset(
                'assets/opt-2.png',
                width: 44,
                height: 44,
                fit: BoxFit.contain,
              ),
            ),
            _buildNavItem(
              index: 2,
              label: 'COS',
              iconWidget: Builder(
                builder: (context) {
                  final isSelected = _currentIndex == 2;
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(
                        Icons.chat_bubble_rounded,
                        size: 44,
                        color: isSelected ? Colors.brown[400] : Colors.grey[500],
                      ),
                      const Positioned(
                        top: 8,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'COS',
                              style: TextStyle(
                                color: Color(0xFF181818),
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                height: 1.0,
                              ),
                            ),
                            Text(
                              'CHAT',
                              style: TextStyle(
                                color: Color(0xFF181818),
                                fontSize: 7,
                                fontWeight: FontWeight.w900,
                                height: 1.0,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            _buildNavItem(
              index: 3,
              label: 'Perfil',
              iconWidget: Image.asset(
                'assets/3.png',
                width: 44,
                height: 44,
                fit: BoxFit.contain,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Banner que aparece cuando no hay conexión. La persistencia offline de
// Firestore encola las escrituras, así que los registros se sincronizan solos
// al volver la red; esto es solo un aviso visual.
class _OfflineBanner extends StatefulWidget {
  const _OfflineBanner();

  @override
  State<_OfflineBanner> createState() => _OfflineBannerState();
}

class _OfflineBannerState extends State<_OfflineBanner> {
  late final Stream<bool> _statusStream;

  @override
  void initState() {
    super.initState();
    _statusStream = ConnectivityService().onStatusChange;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<bool>(
      stream: _statusStream,
      builder: (context, snapshot) {
        // Sin dato aún (o en mock) asumimos conexión: no mostrar nada.
        final online = snapshot.data ?? true;
        if (online) return const SizedBox.shrink();
        return const Material(
          color: Color(0xFF7A3B00),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.cloud_off_rounded, size: 18, color: Colors.white),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Sin conexión — tus registros se sincronizarán al volver',
                      style: TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
