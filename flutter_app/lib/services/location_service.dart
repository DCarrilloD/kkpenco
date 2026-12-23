import 'dart:async';

import 'package:geolocator/geolocator.dart';

import 'auth_service.dart'; // Para leer useMockData

/// Coordenadas en grados.
typedef Coordinates = ({double latitude, double longitude});

/// La ubicación del móvil (GPS). En el modo simulado (Windows y tests) no hay
/// GPS: devuelve una posición de ejemplo en Madrid Río.
class LocationService {
  // Con un poco de variación para que no caigan todas en el mismo punto
  static Coordinates _simulated() => (
        latitude: 40.4115 + (DateTime.now().millisecond % 100) * 0.0001,
        longitude: -3.7122 - (DateTime.now().second % 60) * 0.0001,
      );

  static bool _denied(LocationPermission permission) =>
      permission == LocationPermission.denied ||
      permission == LocationPermission.deniedForever;

  /// La última posición conocida que cachea el SO (coste cero, no enciende el
  /// GPS). No pide permiso: sin permiso o sin posición previa, null.
  Future<Coordinates?> lastKnown() async {
    if (useMockData) return _simulated();
    if (_denied(await Geolocator.checkPermission())) return null;
    final last = await Geolocator.getLastKnownPosition();
    if (last == null) return null;
    return (latitude: last.latitude, longitude: last.longitude);
  }

  /// Posición fresca (enciende el GPS) con un timeout corto y sin pedir
  /// permiso: sin él, null. En el modo simulado también null, y se conservan
  /// las coordenadas ya fijadas.
  Future<Coordinates?> fresh() async {
    if (useMockData) return null;
    if (_denied(await Geolocator.checkPermission())) return null;
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
        timeLimit: Duration(seconds: 5),
      ),
    );
    return (latitude: pos.latitude, longitude: pos.longitude);
  }

  /// La posición que pide el usuario: pide el permiso si hace falta. Lanza una
  /// `Exception` con el motivo, en español, si el GPS está apagado, no hay
  /// permiso o tarda demasiado. No hay plan B por IP: quien niega el permiso no
  /// quiere que se le localice (y Google Play no lo permite).
  Future<Coordinates> current() async {
    if (useMockData) {
      await Future<void>.delayed(const Duration(milliseconds: 1000));
      return _simulated();
    }

    // Verificar si el servicio está activo
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('Los servicios de ubicación GPS están desactivados.');
    }

    // Verificar y solicitar permisos
    var permission = await Geolocator.checkPermission();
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
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 6),
        ),
      );
      return (latitude: position.latitude, longitude: position.longitude);
    } on TimeoutException {
      throw Exception('El GPS ha tardado demasiado en responder. Inténtalo de nuevo.');
    }
  }
}
