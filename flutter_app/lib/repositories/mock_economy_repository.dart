import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'economy_repository.dart';

/// Economía simulada (Windows y tests), guardada en SharedPreferences.
class MockEconomyRepository implements EconomyRepository {
  MockEconomyRepository({required this.onKcoinsChanged});

  /// Avisa del saldo nuevo de [userId]: el ranking simulado vive en
  /// `DatabaseService` y muestra los K$.
  final void Function(String userId, int kcoins) onKcoinsChanged;

  @override
  Future<Map<String, dynamic>> getUserZenProfile(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final kcoins = prefs.getInt('zen_kcoins_$userId') ?? 50; // Inicia con 50 de regalo en mock
    final equippedSkin = prefs.getString('zen_equipped_skin_$userId') ?? '💩';
    final unlockedSkins = prefs.getStringList('zen_unlocked_skins_$userId') ?? ['💩'];
    final equippedTitle = prefs.getString('equipped_title_$userId');

    final activePowerups = {
      'shield': prefs.getBool('zen_powerup_shield_$userId') ?? false,
      'spring': prefs.getBool('zen_powerup_spring_$userId') ?? false,
      'magnet': prefs.getBool('zen_powerup_magnet_$userId') ?? false,
      'life': prefs.getBool('zen_powerup_life_$userId') ?? false,
      'passive_magnet': prefs.getBool('zen_passive_magnet_$userId') ?? false,
      'passive_insurance': prefs.getBool('zen_passive_insurance_$userId') ?? false,
    };

    return {
      'kcoins': kcoins,
      'equippedSkin': equippedSkin,
      'unlockedSkins': unlockedSkins,
      'equippedTitle': equippedTitle,
      'activePowerups': activePowerups,
    };
  }

  @override
  Future<void> addKcoins(String userId, int amount) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'zen_kcoins_$userId';
      final current = prefs.getInt(key) ?? 50;
      final newAmt = (current + amount).clamp(0, 99999);
      await prefs.setInt(key, newAmt);
      onKcoinsChanged(userId, newAmt);

      if (newAmt >= 500) {
        await unlockAchievement(userId, 'caca_capitalist');
      }
    } catch (e) {
      debugPrint('Error al agregar Kcoins: $e');
    }
  }

  @override
  Future<bool> grantChatReward(String userId, ChatReward reward, {DateTime? now}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'chat_rewards_$userId';
      final raw = prefs.getString(key);
      final next = nextChatRewards(
          raw == null ? null : jsonDecode(raw), reward, now ?? DateTime.now());
      if (next == null) return false;
      await prefs.setString(key, jsonEncode(next));
      await addKcoins(userId, reward.kcoins);
      return true;
    } catch (e) {
      debugPrint('Error al dar la recompensa del chat: $e');
      return false;
    }
  }

  @override
  Future<bool> buySkin(String userId, String skin, int cost) async {
    try {
      final profile = await getUserZenProfile(userId);
      final kcoins = (profile['kcoins'] as num?)?.toInt() ?? 0;
      final unlocked = List<String>.from(profile['unlockedSkins'] as Iterable);

      if (kcoins < cost || unlocked.contains(skin)) {
        return false;
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('zen_kcoins_$userId', kcoins - cost);
      unlocked.add(skin);
      await prefs.setStringList('zen_unlocked_skins_$userId', unlocked);

      if (unlocked.length >= 3) {
        await unlockAchievement(userId, 'fashion_poop');
      }
      return true;
    } catch (e) {
      debugPrint('Error al comprar skin: $e');
      return false;
    }
  }

  @override
  Future<bool> buyPowerup(String userId, String powerupId, int cost,
      {bool isPassive = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final currentCoins = prefs.getInt('zen_kcoins_$userId') ?? 50;

      if (currentCoins < cost) return false;

      await prefs.setInt('zen_kcoins_$userId', currentCoins - cost);
      if (isPassive) {
        await prefs.setBool('zen_passive_${powerupId}_$userId', true);
      } else {
        await prefs.setBool('zen_powerup_${powerupId}_$userId', true);
      }
      onKcoinsChanged(userId, currentCoins - cost);
      return true;
    } catch (e) {
      debugPrint('Error en transacción de powerup: $e');
      return false;
    }
  }

  @override
  Future<void> consumePowerup(String userId, String powerupId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('zen_powerup_${powerupId}_$userId', false);
    } catch (e) {
      debugPrint('Error al consumir powerup: $e');
    }
  }

  @override
  Future<void> equipSkin(String userId, String skin) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('zen_equipped_skin_$userId', skin);
    } catch (e) {
      debugPrint('Error al equipar skin: $e');
    }
  }

  @override
  Future<void> unlockAchievement(String userId, String achievementId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'unlocked_achievements_$userId';
      final list = prefs.getStringList(key) ?? ['first_poop'];
      if (!list.contains(achievementId)) {
        list.add(achievementId);
        await prefs.setStringList(key, list);
      }
    } catch (e) {
      debugPrint('Error al desbloquear logro: $e');
    }
  }
}
