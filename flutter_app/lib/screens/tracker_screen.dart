import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/error_messages.dart';
import '../utils/text_limits.dart';
import '../models/event.dart';
import '../models/chat_message.dart';
import '../services/auth_service.dart';
import '../services/database_service.dart';
import '../services/widget_data_service.dart';
import '../widgets/responsive_layout.dart';
import 'juanito_mode_screen.dart';

class TrackerScreen extends StatefulWidget {
  const TrackerScreen({super.key});

  /// Petición externa de arranque del cronómetro (widget «El Trono»):
  /// millisSinceEpoch del instante de inicio. La escribe MainNavigationScreen
  /// al recibir el deep link y el tracker la consume al montarse o al vuelo.
  static final ValueNotifier<int?> tronoStartRequest = ValueNotifier<int?>(null);

  @override
  State<TrackerScreen> createState() => _TrackerScreenState();
}

class _TrackerScreenState extends State<TrackerScreen> with WidgetsBindingObserver {
  final _dbService = DatabaseService();
  final _authService = AuthService();
  final _notesController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  Consistency _selectedConsistency = Consistency.normal;
  LocationTag _selectedLocation = LocationTag.casa;
  // BUG-8 (D2a): sin elegirlos, poop_rainbow, perfect_attendance y
  // hard_worker eran inalcanzables y el +5 K$ de dificultad no existía
  PoopColor _selectedColor = PoopColor.cafe;
  int _difficulty = 3;
  double _durationMinutes = 5.0; // Valor por defecto
  bool _isLoading = false;

  // Geolocation state
  double? _latitude;
  double? _longitude;
  bool _isGettingGPS = false;
  bool _autoGeolocate = false;
  bool _isHistoryExpanded = false;

  // History Pagination variables
  final List<KKEvent> _eventsList = [];
  Object? _lastCursor;
  bool _hasMore = true;
  bool _loadingHistory = false;

  bool _isAdmin = false;

  bool _isStopwatchRunning = false;
  int _stopwatchSeconds = 0;
  Timer? _stopwatchTimer;
  // Instante de inicio (menos lo ya acumulado): los segundos se derivan del
  // reloj de pared para no perder el tiempo con la pantalla apagada
  DateTime? _stopwatchStart;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scrollController.addListener(_scrollListener);
    _loadFirstPage();
    _loadAutoGeolocatePreference();
    _checkAdminStatus();
    TrackerScreen.tronoStartRequest.addListener(_handleTronoRequest);
    // Consumir una petición que llegara antes de montar esta pantalla
    WidgetsBinding.instance.addPostFrameCallback((_) => _handleTronoRequest());
  }

  // Widget «El Trono»: arranca el cronómetro desde el instante pedido
  void _handleTronoRequest() {
    final startMillis = TrackerScreen.tronoStartRequest.value;
    if (startMillis == null || !mounted) return;
    TrackerScreen.tronoStartRequest.value = null; // consumida

    _stopwatchTimer?.cancel();
    setState(() {
      _isStopwatchRunning = true;
      _stopwatchStart = DateTime.fromMillisecondsSinceEpoch(startMillis);
      _syncStopwatchSeconds();
    });
    _startStopwatchTicker();
  }

  Future<void> _checkAdminStatus() async {
    final user = _authService.currentUser;
    if (user != null) {
      final admin = await _dbService.isAdminUser(user.uid);
      if (mounted) {
        setState(() {
          _isAdmin = admin;
        });
      }
    }
  }

  Future<void> _loadAutoGeolocatePreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _autoGeolocate = prefs.getBool('auto_geolocate') ?? false;
      });
      if (_autoGeolocate) {
        // Al arrancar solo usamos la última posición conocida (coste cero, sin
        // encender el GPS). La posición fresca se pide al guardar (_saveEvent).
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _getLastKnownLocation();
          }
        });
      }
    } catch (e) {
      debugPrint('Error al cargar preferencia auto_geolocate: $e');
    }
  }

  @override
  void dispose() {
    TrackerScreen.tronoStartRequest.removeListener(_handleTronoRequest);
    WidgetsBinding.instance.removeObserver(this);
    _stopwatchTimer?.cancel();
    _scrollController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  // Recalcula los segundos a partir del instante de inicio
  void _syncStopwatchSeconds() {
    final start = _stopwatchStart;
    if (start != null) {
      _stopwatchSeconds = DateTime.now().difference(start).inSeconds;
    }
  }

  void _startStopwatchTicker() {
    _stopwatchTimer?.cancel();
    _stopwatchTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(_syncStopwatchSeconds);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive || state == AppLifecycleState.hidden) {
      // Parar el tick ahorra batería; el tiempo no se pierde porque al
      // volver se deriva de _stopwatchStart
      if (_isStopwatchRunning && _stopwatchTimer != null) {
        _stopwatchTimer?.cancel();
        _stopwatchTimer = null;
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_isStopwatchRunning && _stopwatchTimer == null) {
        setState(_syncStopwatchSeconds);
        _startStopwatchTicker();
      }
    }
  }

  void _scrollListener() {
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200) {
      if (_hasMore && !_loadingHistory) {
        _loadNextPage();
      }
    }
  }

  Future<void> _loadFirstPage() async {
    final user = _authService.currentUser;
    if (user == null) return;
    setState(() {
      _loadingHistory = true;
    });
    try {
      final res = await _dbService.getEventsPaged(user.uid, limit: 15);
      if (!mounted) return;
      setState(() {
        _eventsList.clear();
        _eventsList.addAll(res.events);
        _lastCursor = res.cursor;
        _hasMore = res.hasMore;
      });
    } catch (e) {
      debugPrint('Error loading events: $e');
    } finally {
      if (mounted) {
        setState(() {
          _loadingHistory = false;
        });
      }
    }
  }

  Future<void> _loadNextPage() async {
    final user = _authService.currentUser;
    if (user == null) return;
    setState(() {
      _loadingHistory = true;
    });
    try {
      final res = await _dbService.getEventsPaged(user.uid, limit: 15, cursor: _lastCursor);
      if (!mounted) return;
      setState(() {
        _eventsList.addAll(res.events);
        _lastCursor = res.cursor;
        _hasMore = res.hasMore;
      });
    } catch (e) {
      debugPrint('Error loading next events page: $e');
    } finally {
      if (mounted) {
        setState(() {
          _loadingHistory = false;
        });
      }
    }
  }

  Future<Map<String, double>?> _getLocationByIP() async {
    try {
      // ipwho.is ofrece HTTPS en su tier gratuito (ip-api.com solo HTTP,
      // bloqueado por la política cleartext de Android)
      final response = await http
          .get(Uri.parse('https://ipwho.is/'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          final double lat = (data['latitude'] as num).toDouble();
          final double lon = (data['longitude'] as num).toDouble();
          return {'latitude': lat, 'longitude': lon};
        }
      }
    } catch (e) {
      debugPrint('Error en fallback de IP: $e');
    }
    return null;
  }

  // Ubicación de arranque con autolocalización: usa la última posición conocida
  // que la cachea el SO (coste cero, no enciende el GPS). No muestra snackbars
  // ni pide permiso: si no hay permiso o posición previa, simplemente no fija nada.
  Future<void> _getLastKnownLocation() async {
    if (useMockData) {
      // En simulación fijamos unas coordenadas de ejemplo, sin snackbar.
      setState(() {
        _latitude = 40.4115 + (DateTime.now().millisecond % 100) * 0.0001;
        _longitude = -3.7122 - (DateTime.now().second % 60) * 0.0001;
      });
      return;
    }
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }
      final last = await Geolocator.getLastKnownPosition();
      if (last != null && mounted) {
        setState(() {
          _latitude = last.latitude;
          _longitude = last.longitude;
        });
      }
    } catch (e) {
      debugPrint('No se pudo obtener la última ubicación conocida: $e');
    }
  }

  // Posición fresca (enciende el GPS) que se pide al guardar el evento cuando la
  // autolocalización está activa. Best-effort con timeout corto; si falla se
  // conservan las coordenadas ya fijadas (última conocida del arranque).
  Future<void> _refreshFreshLocation() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 5),
        ),
      );
      _latitude = pos.latitude;
      _longitude = pos.longitude;
    } catch (e) {
      debugPrint('No se pudo refrescar la ubicación al guardar: $e');
    }
  }

  Future<void> _getCurrentLocation() async {
    setState(() {
      _isGettingGPS = true;
    });

    try {
      HapticFeedback.lightImpact();

      if (useMockData) {
        // Simular obtención de coordenadas (ej: Madrid Río)
        await Future<void>.delayed(const Duration(milliseconds: 1000));
        if (!mounted) return;
        setState(() {
          _latitude = 40.4115 + (DateTime.now().millisecond % 100) * 0.0001;
          _longitude = -3.7122 - (DateTime.now().second % 60) * 0.0001;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('📍 Ubicación simulada con éxito (Madrid Río)'),
              backgroundColor: Colors.green,
            ),
          );
        }
        return;
      }

      try {
        // Verificar si el servicio está activo
        bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
        if (!serviceEnabled) {
          throw Exception('Los servicios de ubicación GPS están desactivados.');
        }

        // Verificar y solicitar permisos
        LocationPermission permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
          if (permission == LocationPermission.denied) {
            throw Exception('Permisos de ubicación denegados.');
          }
        }

        if (permission == LocationPermission.deniedForever) {
          throw Exception('Permisos de ubicación denegados permanentemente en ajustes.');
        }

        // Obtener posición actual con timeout de 6 segundos
        final position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 6),
          ),
        );

        if (!mounted) return;
        setState(() {
          _latitude = position.latitude;
          _longitude = position.longitude;
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('📍 Ubicación fijada por GPS con éxito'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } catch (gpsError) {
        debugPrint('Fallo de GPS nativo: $gpsError. Activando fallback por IP...');
        
        // Intentar fallback por IP
        final ipLocation = await _getLocationByIP();
        if (!mounted) return;
        if (ipLocation != null) {
          setState(() {
            _latitude = ipLocation['latitude'];
            _longitude = ipLocation['longitude'];
          });
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('🌐 GPS falló. Ubicación estimada por IP fijada con éxito.'),
                backgroundColor: Colors.brown,
              ),
            );
          }
        } else {
          throw Exception('${gpsError.toString().replaceFirst('Exception: ', '')} (Y el fallback de IP también falló).');
        }
      }

    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error de geolocalización: ${mensajeDeError(e)}'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isGettingGPS = false;
        });
      }
    }
  }

  Future<void> _launchMap(double lat, double lon) async {
    final url = Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lon');
    try {
      // Intentamos abrir la URL directamente sin comprobar canLaunchUrl (que requiere manifiesto extra en Android 11+)
      final success = await launchUrl(url, mode: LaunchMode.externalApplication);
      if (!success) {
        throw 'No se pudo abrir la URL del mapa. Verifica que tienes un navegador instalado.';
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al abrir mapa: ${mensajeDeError(e)}')),
        );
      }
    }
  }

  Future<void> _saveEvent() async {
    final user = _authService.currentUser;
    if (user == null) return;

    setState(() {
      _isLoading = true;
    });

    try {
      // Con autolocalización activa, la posición fresca se pide aquí (no en cada
      // arranque): es el momento en que la ubicación importa de verdad.
      if (_autoGeolocate && !useMockData) {
        await _refreshFreshLocation();
      }

      final durationSecs = _stopwatchSeconds > 0 ? _stopwatchSeconds : (_durationMinutes * 60).toInt();

      final newEvent = KKEvent(
        id: '', // El ID real lo genera addEvent (Firestore o mock)
        userId: user.uid,
        displayName: user.displayName,
        timestamp: DateTime.now(),
        duration: durationSecs,
        consistency: _selectedConsistency,
        color: _selectedColor,
        location: _selectedLocation,
        difficulty: _difficulty,
        estimatedWeight: KKEvent.calculateWeight(
          consistency: _selectedConsistency,
          durationSeconds: durationSecs,
          difficulty: _difficulty,
        ),
        notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
        latitude: _latitude,
        longitude: _longitude,
      );

      // addEvent devuelve el evento con su ID REAL: insertar ese en la lista
      // local. Antes se insertaba uno con ID falso 'mock_...' y el botón de
      // eliminar (primeros 5 minutos) apuntaba a un doc inexistente.
      final savedEvent = await _dbService.addEvent(newEvent);

      // Haptic feedback impact when saving poop
      HapticFeedback.mediumImpact();

      _stopwatchTimer?.cancel();
      _isStopwatchRunning = false;
      _stopwatchSeconds = 0;
      _stopwatchStart = null;
      _notesController.clear();
      setState(() {
        _selectedConsistency = Consistency.normal;
        _selectedLocation = LocationTag.casa;
        _selectedColor = PoopColor.cafe;
        _difficulty = 3;
        _durationMinutes = 5.0;
        _latitude = null;
        _longitude = null;
        // Prepend new element to local paginated list
        _eventsList.insert(0, savedEvent);
      });

      // Actualizar los widgets de escritorio (racha, contadores, última KK)
      unawaited(WidgetDataService.refresh());

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('💩 Registro guardado con éxito'),
            backgroundColor: Colors.brown,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al guardar: ${mensajeDeError(e)}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }
  Future<void> _sharePoopToChat(KKEvent event) async {
    final user = _authService.currentUser;
    if (user == null) return;

    final metadata = {
      'weight': event.estimatedWeight,
      'consistency': event.consistency.displayName,
      'location': event.location.displayName,
      'difficulty': event.difficulty,
      'color': event.color.displayName,
      if (event.latitude != null) 'latitude': event.latitude,
      if (event.longitude != null) 'longitude': event.longitude,
    };

    final chatMsg = ChatMessage(
      id: '',
      userId: user.uid,
      displayName: user.displayName,
      content: '¡Ha compartido un registro de caca! 💩',
      timestamp: DateTime.now(),
      type: 'share_poop',
      metadata: metadata,
    );

    try {
      await _dbService.sendChatMessage(chatMsg);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('💩 Registro compartido en el chat COS'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al compartir en chat: ${mensajeDeError(e)}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _deletePoopEvent(KKEvent event) async {
    final user = _authService.currentUser;
    if (user == null) return;

    final bool isOwner = event.userId == user.uid;
    final bool canDelete = isOwner || _isAdmin;

    if (!canDelete) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No tienes permisos para eliminar este registro.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
      return;
    }

    if (!_isAdmin) {
      final diff = DateTime.now().difference(event.timestamp).inMinutes;
      if (diff >= 5) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Solo puedes eliminar registros durante los primeros 5 minutos.'),
              backgroundColor: Colors.redAccent,
            ),
          );
        }
        return;
      }
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: const Text('¿Eliminar registro?', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: const Text('Esta acción borrará este registro de caca permanentemente y no se puede deshacer.', style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Eliminar', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() {
      _isLoading = true;
    });

    try {
      await _dbService.deleteEvent(event);

      setState(() {
        _eventsList.removeWhere((e) => e.id == event.id);
      });

      // Actualizar los widgets de escritorio (racha, contadores, última KK)
      unawaited(WidgetDataService.refresh());

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🗑️ Registro eliminado con éxito'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al eliminar: ${mensajeDeError(e)}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _showInfoModal() {
    showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E1E1E),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.info_outline_rounded, color: Colors.blueAccent),
              SizedBox(width: 10),
              Text('¿Cómo registrar?', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
          content: const SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '1. Elige la Consistencia:',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
                Text(
                  'Cada tipo (Cabra, Normal...) tiene un peso base diferente. Cuanto más "pesada" sea, más KKKoins ganarás.',
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
                SizedBox(height: 12),
                Text(
                  '2. Tiempo exacto vs estimado:',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
                Text(
                  'El botón del cronómetro manda sobre la barra de tiempo. Es decir, si activas el cronómetro mientras estás en el baño, se guardará el tiempo exacto, ignorando lo que marque la barra. Si te has olvidado de encenderlo, no pasa nada, simplemente usa la barra para poner un tiempo estimado.',
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
                SizedBox(height: 12),
                Text(
                  '3. Elige color y dificultad:',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
                Text(
                  'Una mayor dificultad añadirá un bonus a los gramos finales, y con 4 o 5 ganas 5 KKKoins extra. Hay logros por los colores y por las rachas de dificultad.',
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
                SizedBox(height: 12),
                Text(
                  '4. Modo Juanito:',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
                Text(
                  '¿Te aburres en el trono? Activa el "Modo Juanito" para echar una partida a minijuegos y ganar KKKoins extras mientras esperas a terminar tu obra.',
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('¡Entendido!', style: TextStyle(color: Colors.blueAccent, fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  Widget _buildConsistencyCard(Consistency consistency, IconData icon, Color activeColor) {
    final isSelected = _selectedConsistency == consistency;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          setState(() {
            _selectedConsistency = consistency;
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: isSelected ? activeColor.withAlpha(51) : const Color(0xFF1E1E1E),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected ? activeColor : Colors.transparent,
              width: 2,
            ),
          ),
          child: Column(
            children: [
              Icon(
                icon,
                color: isSelected ? activeColor : Colors.grey[400],
                size: 28,
              ),
              const SizedBox(height: 6),
              Text(
                consistency.displayName,
                style: TextStyle(
                  color: isSelected ? Colors.white : Colors.grey[400],
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${consistency.baseWeight}g',
                style: TextStyle(
                  color: isSelected ? activeColor.withAlpha(200) : Colors.grey[600],
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }



  static const Map<PoopColor, Color> _swatches = {
    PoopColor.cafe: Color(0xFF6D4C41),
    PoopColor.amarillo: Color(0xFFFBC02D),
    PoopColor.verde: Color(0xFF558B2F),
    PoopColor.negro: Color(0xFF212121),
    PoopColor.rojo: Color(0xFFC62828),
    PoopColor.arcilla: Color(0xFFD7CCC8),
  };

  Widget _buildColorDot(PoopColor color) {
    final isSelected = _selectedColor == color;
    return Semantics(
      label: 'Color ${color.displayName}',
      selected: isSelected,
      button: true,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          setState(() => _selectedColor = color);
        },
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: _swatches[color],
            shape: BoxShape.circle,
            border: Border.all(
              color: isSelected ? Colors.white : Colors.white24,
              width: isSelected ? 3 : 1,
            ),
          ),
          child: isSelected
              ? Icon(Icons.check_rounded,
                  size: 20,
                  color: color == PoopColor.amarillo || color == PoopColor.arcilla
                      ? Colors.black87
                      : Colors.white)
              : null,
        ),
      ),
    );
  }

  Widget _buildDifficultyChip(int level) {
    final isSelected = _difficulty == level;
    return Expanded(
      child: Semantics(
        label: 'Dificultad $level',
        selected: isSelected,
        button: true,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: () {
            HapticFeedback.lightImpact();
            setState(() => _difficulty = level);
          },
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: isSelected ? Colors.brown[900]?.withAlpha(102) : const Color(0xFF1E1E1E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected ? Colors.brown[400]! : Colors.transparent,
                width: 1.5,
              ),
            ),
            child: Text(
              '$level',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isSelected ? Colors.white : Colors.grey[500],
                fontSize: 16,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
        ),
      ),
    );
  }

  IconData _getLocationIcon(LocationTag location) {
    switch (location) {
      case LocationTag.casa:
        return Icons.home_rounded;
      case LocationTag.trabajo:
        return Icons.business_center_rounded;
      case LocationTag.publico:
        return Icons.wc_rounded;
      case LocationTag.naturaleza:
        return Icons.forest_rounded;
      case LocationTag.visita:
        return Icons.people_alt_rounded;
    }
  }



  @override
  Widget build(BuildContext context) {
    final user = _authService.currentUser;
    if (user == null) return const Center(child: CircularProgressIndicator());

    return ResponsiveLayout(
      child: Scaffold(
        backgroundColor: const Color(0xFF000000),
        body: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                controller: _scrollController,
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 24.0),
                      child: Image.asset(
                        'assets/images/tracker_logo.png',
                        height: MediaQuery.of(context).size.height * 0.30,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.high,
                        isAntiAlias: true,
                      ),
                    ),
                    const SizedBox(height: 16),


                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Consistencia',
                        style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      IconButton(
                        icon: const Icon(Icons.info_outline_rounded, color: Colors.blueAccent),
                        onPressed: _showInfoModal,
                        tooltip: 'Cómo funciona',
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _buildConsistencyCard(Consistency.cabra, Icons.scatter_plot_rounded, Colors.brown),
                      const SizedBox(width: 8),
                      _buildConsistencyCard(Consistency.espurruteo, Icons.water_drop_rounded, Colors.blue),
                      const SizedBox(width: 8),
                      _buildConsistencyCard(Consistency.normal, Icons.check_circle_outline_rounded, Colors.green),
                      const SizedBox(width: 8),
                      _buildConsistencyCard(Consistency.jurasica, Icons.terrain_rounded, Colors.orange),
                    ],
                  ),
                  const SizedBox(height: 28),

                  // Selector de Ubicación
                  const Text(
                    'Lugar',
                    style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: LocationTag.values.where((l) => l != LocationTag.publico).map((locVal) {
                      final isSelected = _selectedLocation == locVal;
                      final locIcon = _getLocationIcon(locVal);

                      return Expanded(
                        child: GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            setState(() {
                              _selectedLocation = locVal;
                            });
                          },
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: isSelected ? Colors.brown[900]?.withAlpha(102) : const Color(0xFF1E1E1E),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected ? Colors.brown[400]! : Colors.transparent,
                                width: 1.5,
                              ),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  locIcon,
                                  size: 20,
                                  color: isSelected ? Colors.brown[300] : Colors.grey[400],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  locVal.displayName.split(' ')[0], // Ejemplo: "Baño" de "Baño Público"
                                  style: TextStyle(
                                    color: isSelected ? Colors.white : Colors.grey[500],
                                    fontSize: 10,
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 28),

                  // Selector de Color
                  Text(
                    'Color · ${_selectedColor.displayName}',
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: PoopColor.values.map(_buildColorDot).toList(),
                  ),
                  const SizedBox(height: 28),

                  // Selector de Dificultad (1 = sin esfuerzo, 5 = épica)
                  Text(
                    'Dificultad · $_difficulty${_difficulty >= 4 ? '  (+5 K\$)' : ''}',
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [for (var d = 1; d <= 5; d++) _buildDifficultyChip(d)],
                  ),
                  const SizedBox(height: 28),

                  // Control de Duración y Cronómetro
                  Row(
                    children: [
                      Expanded(
                        flex: 1,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Duración',
                                  style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  '${_durationMinutes.toInt()} min',
                                  style: TextStyle(
                                    color: Colors.brown[400],
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            Slider(
                              value: _durationMinutes,
                              min: 1,
                              max: 60,
                              divisions: 59,
                              activeColor: Colors.brown[400],
                              inactiveColor: Colors.grey[800],
                              onChanged: (val) {
                                if (val.toInt() != _durationMinutes.toInt()) {
                                  HapticFeedback.lightImpact();
                                }
                                setState(() {
                                  _durationMinutes = val;
                                });
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 1,
                        child: GestureDetector(
                          onTap: () {
                            if (_isStopwatchRunning) {
                              HapticFeedback.heavyImpact();
                              _stopwatchTimer?.cancel();
                              setState(() {
                                _syncStopwatchSeconds();
                                _isStopwatchRunning = false;
                                _stopwatchStart = null;
                              });
                            } else {
                              HapticFeedback.mediumImpact();
                              setState(() {
                                _isStopwatchRunning = true;
                                // Reanudar conservando los segundos ya acumulados
                                _stopwatchStart = DateTime.now().subtract(Duration(seconds: _stopwatchSeconds));
                              });
                              _startStopwatchTicker();
                            }
                          },
                          onLongPress: () {
                            // Resetear cronómetro si se mantiene pulsado
                            if (!_isStopwatchRunning && _stopwatchSeconds > 0) {
                              HapticFeedback.vibrate();
                              setState(() {
                                _stopwatchSeconds = 0;
                              });
                            }
                          },
                          child: Container(
                            height: 60,
                            decoration: BoxDecoration(
                              color: _isStopwatchRunning ? Colors.redAccent.withAlpha(50) : (_stopwatchSeconds > 0 ? Colors.greenAccent.withAlpha(20) : const Color(0xFF1E1E1E)),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: _isStopwatchRunning ? Colors.redAccent : (_stopwatchSeconds > 0 ? Colors.greenAccent : Colors.white12),
                                width: 1.5,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  _isStopwatchRunning ? Icons.stop_rounded : (_stopwatchSeconds > 0 ? Icons.play_arrow_rounded : Icons.timer_rounded),
                                  color: _isStopwatchRunning ? Colors.redAccent : (_stopwatchSeconds > 0 ? Colors.greenAccent : Colors.grey),
                                  size: 20,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _stopwatchSeconds > 0 
                                      ? '${(_stopwatchSeconds ~/ 60).toString().padLeft(2, '0')}:${(_stopwatchSeconds % 60).toString().padLeft(2, '0')}'
                                      : 'Cronometrar',
                                  style: TextStyle(
                                    color: _isStopwatchRunning ? Colors.redAccent : (_stopwatchSeconds > 0 ? Colors.greenAccent : Colors.grey),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),

                  // Geolocalización GPS
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Geolocalización',
                        style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      if (_latitude != null && _longitude != null)
                        Text(
                          '📍 Fijo: ${_latitude!.toStringAsFixed(4)}, ${_longitude!.toStringAsFixed(4)}',
                          style: const TextStyle(color: Colors.greenAccent, fontSize: 12, fontWeight: FontWeight.bold),
                        )
                      else if (_isGettingGPS)
                        const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(strokeWidth: 1.5, color: Colors.brown),
                            ),
                            SizedBox(width: 6),
                            Text(
                              'Buscando satélites...',
                              style: TextStyle(color: Colors.amberAccent, fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                          ],
                        )
                      else
                        const Text(
                          'Sin fijar',
                          style: TextStyle(color: Colors.grey, fontSize: 12),
                        ),
                    ],
                  ),
                  if (!_autoGeolocate) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _isGettingGPS ? null : _getCurrentLocation,
                      icon: _isGettingGPS
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.brown),
                            )
                          : Icon(
                              _latitude != null ? Icons.gps_fixed_rounded : Icons.gps_not_fixed_rounded,
                              color: _latitude != null ? Colors.greenAccent : Colors.brown[300],
                            ),
                      label: Text(
                        _isGettingGPS
                            ? 'Buscando satélites...'
                            : (_latitude != null ? 'Ubicación Fijada (Pulsar para refrescar)' : 'Geolocaliza la KK'),
                        style: TextStyle(
                          color: _latitude != null ? Colors.greenAccent : Colors.white70,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(
                          color: _latitude != null ? Colors.greenAccent : (Colors.brown[500]!),
                          width: 1.5,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ],
                  const SizedBox(height: 28),

                  // Notas
                  TextField(
                    controller: _notesController,
                    inputFormatters: [LengthLimitingTextInputFormatter(maxNotesLength)],
                    style: const TextStyle(color: Colors.white),
                    maxLines: 2,
                    decoration: InputDecoration(
                      hintText: 'Notas o reflexiones (opcional)...',
                      hintStyle: TextStyle(color: Colors.grey[600]),
                      filled: true,
                      fillColor: const Color(0xFF1E1E1E),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Botones Registrar KK & Modo Juanito
                  Row(
                    children: [
                      // Botón Registrar KK (Premium)
                      Expanded(
                        child: ElevatedButton(
                          onPressed: _isLoading ? null : _saveEvent,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.brown[600],
                            foregroundColor: Colors.white,
                            elevation: 4,
                            shadowColor: Colors.brown.withAlpha(80),
                            padding: const EdgeInsets.symmetric(vertical: 36),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: _isLoading
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text(
                                  'Registrar KK 💩',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                                ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Botón Modo Juanito (Premium con presencia)
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            HapticFeedback.mediumImpact();
                            final double? duration = await Navigator.push<double>(
                              context,
                              MaterialPageRoute(builder: (context) => const JuanitoModeScreen()),
                            );
                            if (duration != null && mounted) {
                              setState(() {
                                _durationMinutes = duration.clamp(1.0, 60.0);
                              });
                            }
                          },
                          icon: const Icon(Icons.self_improvement_rounded, color: Colors.amberAccent, size: 30),
                          label: const Text(
                            'Modo Juanito',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.amberAccent, fontSize: 18, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF231712), // Marrón café muy oscuro
                            foregroundColor: Colors.amberAccent,
                            elevation: 4,
                            shadowColor: Colors.amber.withAlpha(40),
                            padding: const EdgeInsets.symmetric(vertical: 36),
                            side: BorderSide(color: Colors.amber[700]!.withAlpha(120), width: 1.5),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 36),

                  // Encabezado del Historial Desplegable
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _isHistoryExpanded = !_isHistoryExpanded;
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E1E1E),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: _isHistoryExpanded ? Colors.brown[900]! : Colors.transparent,
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.history_rounded, color: Colors.brown, size: 22),
                              const SizedBox(width: 10),
                              const Text(
                                'Tu Historial Reciente',
                                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                              if (_eventsList.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.brown[900],
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '${_eventsList.length}',
                                    style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          AnimatedRotation(
                            turns: _isHistoryExpanded ? 0.5 : 0.0,
                            duration: const Duration(milliseconds: 200),
                            child: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.grey, size: 24),
                          ),
                        ],
                      ),
                    ),
                  ),

                  if (_isHistoryExpanded) ...[
                    const SizedBox(height: 18),
                    // Historial paginado con scroll
                    if (_eventsList.isEmpty && !_loadingHistory)
                      Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E1E1E),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Aún no has registrado ninguna sesión.',
                          style: TextStyle(color: Colors.grey[500]),
                          textAlign: TextAlign.center,
                        ),
                      )
                  else
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _eventsList.length + (_hasMore ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == _eventsList.length) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: Center(child: CircularProgressIndicator(color: Colors.brown)),
                          );
                        }

                        final event = _eventsList[index];
                        Color indicatorColor;
                        IconData indicatorIcon;

                        switch (event.consistency) {
                          case Consistency.cabra:
                            indicatorColor = Colors.brown;
                            indicatorIcon = Icons.scatter_plot_rounded;
                            break;
                          case Consistency.normal:
                            indicatorColor = Colors.green;
                            indicatorIcon = Icons.check_circle_outline_rounded;
                            break;
                          case Consistency.jurasica:
                            indicatorColor = Colors.orange;
                            indicatorIcon = Icons.terrain_rounded;
                            break;
                          case Consistency.espurruteo:
                            indicatorColor = Colors.blue;
                            indicatorIcon = Icons.water_drop_rounded;
                            break;
                        }

                        final locIcon = _getLocationIcon(event.location);

                        return Card(
                          color: const Color(0xFF1E1E1E),
                          margin: const EdgeInsets.only(bottom: 18),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Fila superior (Consistencia + Fecha + Compartir + GPS)
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(indicatorIcon, color: indicatorColor, size: 20),
                                        const SizedBox(width: 8),
                                        Text(
                                          event.consistency.displayName,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15,
                                          ),
                                        ),
                                      ],
                                    ),
                                    Row(
                                      children: [
                                        Text(
                                          DateFormat('dd MMM yyyy, HH:mm').format(event.timestamp),
                                          style: TextStyle(color: Colors.grey[500], fontSize: 12),
                                        ),
                                        const SizedBox(width: 12),
                                        if (event.latitude != null && event.longitude != null) ...[
                                          IconButton(
                                            icon: const Icon(Icons.map_rounded, size: 16, color: Colors.greenAccent),
                                            tooltip: 'Ver en Mapa',
                                            constraints: const BoxConstraints(),
                                            padding: EdgeInsets.zero,
                                            onPressed: () => _launchMap(event.latitude!, event.longitude!),
                                          ),
                                          const SizedBox(width: 8),
                                        ],
                                        IconButton(
                                          icon: const Icon(Icons.share_rounded, size: 16, color: Colors.grey),
                                          tooltip: 'Compartir en Chat',
                                          constraints: const BoxConstraints(),
                                          padding: EdgeInsets.zero,
                                          onPressed: () => _sharePoopToChat(event),
                                        ),
                                        if (event.userId == user.uid &&
                                            DateTime.now().difference(event.timestamp).inMinutes < 5) ...[
                                          const SizedBox(width: 8),
                                          IconButton(
                                            icon: const Icon(Icons.close_rounded, size: 16, color: Colors.redAccent),
                                            tooltip: 'Eliminar Registro',
                                            constraints: const BoxConstraints(),
                                            padding: EdgeInsets.zero,
                                            onPressed: () => _deletePoopEvent(event),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),

                                // Grid de detalles (Color, Lugar, Esfuerzo, Peso)
                                Wrap(
                                  spacing: 16,
                                  runSpacing: 8,
                                  children: [
                                    // Peso
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.scale_rounded, color: Colors.grey, size: 16),
                                        const SizedBox(width: 4),
                                        Text(
                                          '${event.estimatedWeight} g (est)',
                                          style: const TextStyle(color: Colors.white70, fontSize: 13),
                                        ),
                                      ],
                                    ),
                                    // Lugar
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(locIcon, color: Colors.grey, size: 16),
                                        const SizedBox(width: 4),
                                        Text(
                                          event.location.displayName,
                                          style: const TextStyle(color: Colors.white70, fontSize: 13),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),

                                if (event.duration != null) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    'Duración en el trono: ${(event.duration! / 60).round()} min',
                                    style: TextStyle(color: Colors.grey[400], fontSize: 13),
                                  ),
                                ],
                                if (event.notes != null && event.notes!.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    'Observaciones: ${event.notes}',
                                    style: TextStyle(
                                      color: Colors.grey[400],
                                      fontStyle: FontStyle.italic,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
        ),
      ),
    );
  }
}
