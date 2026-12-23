import 'dart:async';

import 'admin_repository.dart';

/// Admin simulado (Windows y tests): la lista blanca vive en memoria.
class MockAdminRepository implements AdminRepository {
  MockAdminRepository({required this.currentUserEmail});

  /// Email de la sesión actual (null sin sesión). En el modo simulado es
  /// admin quien tenga 'admin' en el email, además de la cuenta de ejemplo.
  final String? Function() currentUserEmail;

  final List<Map<String, dynamic>> _authorizedEmails = [
    {'email': 'admin@kkpenco.com', 'role': 'admin', 'registered': true},
    {'email': 'amigo@kkpenco.com', 'role': 'user', 'registered': false},
  ];
  final _authorizedEmailsController = StreamController<List<Map<String, dynamic>>>.broadcast();

  void _publish() => _authorizedEmailsController.add(List.from(_authorizedEmails));

  @override
  Future<bool> isAdminUser(String? uid) async {
    if (uid == null) return false;
    final email = currentUserEmail() ?? '';
    return email.contains('admin') || uid == 'mock_uid';
  }

  @override
  Stream<List<Map<String, dynamic>>> getAuthorizedEmails() {
    Future.microtask(_publish);
    return _authorizedEmailsController.stream;
  }

  @override
  Future<void> authorizeEmail(String email, String role) async {
    final cleanEmail = requireWhitelistEmail(email);

    // Verificar si ya existe
    if (_authorizedEmails.any((e) => e['email'] == cleanEmail)) {
      throw Exception(alreadyWhitelistedMessage);
    }
    _authorizedEmails.add({
      'email': cleanEmail,
      'role': role,
      'registered': false,
      'addedAt': DateTime.now(),
    });
    _publish();
  }

  @override
  Future<void> revokeEmail(String email) async {
    final cleanEmail = normalizeWhitelistEmail(email);
    _authorizedEmails.removeWhere((e) => e['email'] == cleanEmail);
    _publish();
  }

  // En el mock ya se guardan redondeadas y no hay doc público con email
  @override
  Future<Map<String, int>> migratePrivacy() async =>
      {'users': 0, 'events': 0, 'chat': 0, 'failed': 0};

  // En el mock no hay cuentas de otros: hace de cuenta su entrada en la lista
  @override
  Future<void> deleteUserAccount(String email) async {
    final cleanEmail = requireWhitelistEmail(email);
    if (cleanEmail == currentUserEmail()) {
      throw Exception('Esa es tu cuenta: bórrala desde tu perfil.');
    }
    if (!_authorizedEmails.any((e) => e['email'] == cleanEmail)) {
      throw Exception('No hay ninguna cuenta con ese correo.');
    }
    await revokeEmail(cleanEmail);
  }
}
