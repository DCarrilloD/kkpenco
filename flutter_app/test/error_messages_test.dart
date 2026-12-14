import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kkpenco/utils/error_messages.dart';

/// ARQ-5 del plan de desarrollo: la UI no debe enseñar errores crudos.
void main() {
  test('las Exception propias se muestran sin el prefijo', () {
    expect(mensajeDeError(Exception('Permisos de ubicación denegados.')),
        'Permisos de ubicación denegados.');
  });

  test('los códigos de Firebase se traducen', () {
    final e = FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied');
    expect(mensajeDeError(e), 'No tienes permiso para hacer esto.');
  });

  test('la reautenticación con Google da mensajes claros (BUG-3)', () {
    final otraCuenta = FirebaseException(plugin: 'firebase_auth', code: 'user-mismatch');
    final cancelada = FirebaseException(plugin: 'firebase_auth', code: 'web-context-canceled');
    expect(mensajeDeError(otraCuenta), contains('cuenta de Google'));
    expect(mensajeDeError(cancelada), contains('cancelado'));
  });

  test('un código de Firebase desconocido conserva el código', () {
    final e = FirebaseException(plugin: 'cloud_firestore', code: 'aborted');
    expect(mensajeDeError(e), contains('aborted'));
  });

  test('un JSON mal formado da un mensaje de formato', () {
    expect(mensajeDeError(const FormatException('x')), contains('formato'));
  });

  test('un texto lanzado con throw se muestra tal cual', () {
    expect(mensajeDeError('No se pudo abrir la URL del mapa.'),
        'No se pudo abrir la URL del mapa.');
  });

  test('cualquier otro error da un texto genérico sin detalles técnicos', () {
    final msg = mensajeDeError(StateError('Bad state: interno'));
    expect(msg, isNot(contains('interno')));
    expect(msg, contains('error inesperado'));
  });
}
