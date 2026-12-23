import 'package:shared_preferences/shared_preferences.dart';

import 'profile_repository.dart';

/// Perfil simulado (Windows y tests) en SharedPreferences. Los logros los
/// guarda la economía simulada (`unlocked_achievements_<uid>`).
class MockProfileRepository implements ProfileRepository {
  MockProfileRepository({required this.onTitleChanged});

  /// El ranking simulado también muestra el título.
  final void Function(String userId, String? title) onTitleChanged;

  @override
  Future<Map<String, dynamic>> getUserData(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final title = prefs.getString('equipped_title_$userId');
    // first_poop desbloqueado por defecto en mock
    final achievements = prefs.getStringList('unlocked_achievements_$userId') ?? ['first_poop'];
    return {
      'equippedTitle': title,
      'achievements': achievements,
    };
  }

  @override
  Future<void> updateUserTitle(String userId, String? title) async {
    final prefs = await SharedPreferences.getInstance();
    if (title != null) {
      await prefs.setString('equipped_title_$userId', title);
    } else {
      await prefs.remove('equipped_title_$userId');
    }
    onTitleChanged(userId, title);
  }

  // En el modo simulado no hay notificaciones push
  @override
  Future<void> saveFcmToken(String userId, String token, {String? replaces}) async {}

  @override
  Future<void> clearFcmToken(String userId, String token) async {}

  @override
  Future<Map<String, bool>> getNotificationPrefs(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return {
      for (final e in defaultNotificationPrefs.entries)
        e.key: prefs.getBool('notif_${e.key}_$userId') ?? e.value,
    };
  }

  @override
  Future<void> updateNotificationPrefs(String userId, Map<String, bool> prefs) async {
    final sp = await SharedPreferences.getInstance();
    for (final e in prefs.entries) {
      await sp.setBool('notif_${e.key}_$userId', e.value);
    }
  }

  @override
  Future<bool> hasAcceptedTerms(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getInt('terms_version_$userId') ?? 0) >= termsVersion;
  }

  @override
  Future<void> acceptTerms(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('terms_version_$userId', termsVersion);
  }
}
