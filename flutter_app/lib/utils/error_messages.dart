import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Convierte un error en un mensaje para el usuario, en español.
///
/// - Las `Exception('…')` propias de la app ya llevan el texto en español:
///   se devuelven sin el prefijo «Exception: ».
/// - Los errores de Firebase se traducen por su código.
/// - Cualquier otro error se resume en un texto genérico; el detalle técnico
///   va al log, no a la pantalla.
String mensajeDeError(Object error) {
  debugPrint('Error mostrado al usuario: $error');
  if (error is FirebaseException) {
    return _mensajesFirebase[error.code] ??
        'Error del servidor (${error.code}). Inténtalo de nuevo.';
  }
  if (error is FormatException) {
    return 'Los datos no tienen un formato válido.';
  }
  // `throw 'texto'`: la app ya lanza así algunos mensajes en español
  if (error is String) return error;
  final texto = error.toString();
  if (error is Exception && texto.startsWith('Exception: ')) {
    return texto.substring('Exception: '.length);
  }
  return 'Ha ocurrido un error inesperado. Inténtalo de nuevo.';
}

const Map<String, String> _mensajesFirebase = {
  // Firestore
  'permission-denied': 'No tienes permiso para hacer esto.',
  'unavailable': 'No hay conexión con el servidor. Inténtalo más tarde.',
  'deadline-exceeded': 'El servidor ha tardado demasiado en responder.',
  'not-found': 'No se ha encontrado el elemento.',
  'unauthenticated': 'Tu sesión ha caducado. Vuelve a iniciar sesión.',
  'resource-exhausted': 'Se ha superado el límite de uso. Inténtalo más tarde.',
  'cancelled': 'La operación se ha cancelado.',
  // Auth
  'network-request-failed': 'Sin conexión a internet.',
  'requires-recent-login': 'Por seguridad, vuelve a iniciar sesión e inténtalo de nuevo.',
  'wrong-password': 'La contraseña no es correcta.',
  'invalid-credential': 'La contraseña no es correcta.',
  // Reautenticación con Google (BUG-3)
  'user-mismatch': 'Esa cuenta de Google no es la de tu sesión.',
  'web-context-canceled': 'Has cancelado la verificación con Google.',
  'web-context-cancelled': 'Has cancelado la verificación con Google.',
  // Storage
  'object-not-found': 'No se ha encontrado el archivo.',
  'unauthorized': 'No tienes permiso para acceder a este archivo.',
  'quota-exceeded': 'Se ha superado el espacio de almacenamiento.',
  'canceled': 'La subida se ha cancelado.',
};
