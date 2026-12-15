import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'economy_repository.dart';

/// Economía sobre el documento `users/{uid}` de Firestore.
class FirestoreEconomyRepository implements EconomyRepository {
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  // Usuarios con 'caca_capitalist' ya desbloqueado en esta sesión (evita un
  // get por cada addKcoins una vez conseguido el logro).
  final Set<String> _capitalistDone = {};

  @override
  Future<Map<String, dynamic>> getUserZenProfile(String userId) async {
    // Perfil por defecto: se usa si el documento no existe o si la lectura de
    // Firestore falla (sin conexión, primer arranque, etc.), para que entrar
    // al Modo Juanito nunca reviente con un error visible al usuario.
    Map<String, dynamic> defaultProfile() => {
      'kcoins': 0,
      'equippedSkin': '💩',
      'unlockedSkins': ['💩'],
      'equippedTitle': null,
      'activePowerups': <String, dynamic>{},
    };

    try {
      final doc = await _db.collection('users').doc(userId).get();
      if (!doc.exists) return defaultProfile();
      final data = doc.data();

      List<String> unlockedSkins = ['💩'];
      if (data?['unlockedSkins'] is Iterable) {
        unlockedSkins = (data!['unlockedSkins'] as Iterable).map((e) => e.toString()).toList();
      }

      return {
        'kcoins': data?['kcoins'] ?? 0,
        'equippedSkin': data?['equippedSkin'] ?? '💩',
        'unlockedSkins': unlockedSkins,
        'equippedTitle': data?['equippedTitle'],
        'activePowerups': data?['activePowerups'] ?? <String, dynamic>{},
      };
    } catch (e) {
      debugPrint('Error leyendo perfil Zen de Firestore: $e');
      return defaultProfile();
    }
  }

  @override
  Future<void> addKcoins(String userId, int amount) async {
    try {
      final userRef = _db.collection('users').doc(userId);
      await userRef.set({
        'kcoins': FieldValue.increment(amount),
      }, SetOptions(merge: true));

      // El logro solo puede desbloquearse con incrementos positivos
      if (amount > 0) await _checkCapitalist(userId);
    } catch (e) {
      debugPrint('Error al agregar Kcoins: $e');
    }
  }

  @override
  Future<bool> grantChatReward(String userId, ChatReward reward, {DateTime? now}) async {
    try {
      // Contador y K$ en la misma transacción: dos reacciones a la vez no
      // pueden colarse por encima del tope. A cambio, sin red la transacción
      // falla y esa recompensa se pierde (addKcoins sí se encola). Solo pasa
      // al compartir una KK: reaccionar ya iba en transacción y las fotos
      // necesitan red para subirse. El tope es del cliente, no de las reglas
      // (como los demás límites acumulados de la economía, D3a).
      final userRef = _db.collection('users').doc(userId);
      final granted = await _db.runTransaction<bool>((transaction) async {
        final snap = await transaction.get(userRef);
        final next = nextChatRewards(
            snap.data()?['chatRewards'], reward, now ?? DateTime.now());
        if (next == null) return false;
        transaction.set(userRef, {
          'kcoins': FieldValue.increment(reward.kcoins),
          'chatRewards': next,
        }, SetOptions(merge: true));
        return true;
      });
      // Los K$ ya están dados: un fallo del logro no debe devolver false
      if (granted) {
        await _checkCapitalist(userId).catchError(
            (Object e) => debugPrint('Error al comprobar caca_capitalist: $e'));
      }
      return granted;
    } catch (e) {
      debugPrint('Error al dar la recompensa del chat: $e');
      return false;
    }
  }

  // Desbloquea 'caca_capitalist' al llegar a 500 K$. Una vez desbloqueado (o
  // verificado en esta sesión) no hace falta releer el saldo tras cada
  // ingreso: los minijuegos y el chat lo llaman muy a menudo.
  Future<void> _checkCapitalist(String userId) async {
    if (_capitalistDone.contains(userId)) return;
    final doc = await _db.collection('users').doc(userId).get();
    final data = doc.data();
    final achievements = List<String>.from(data?['achievements'] as Iterable? ?? const []);
    if (achievements.contains('caca_capitalist')) {
      _capitalistDone.add(userId);
    } else if ((data?['kcoins'] as int? ?? 0) >= 500) {
      _capitalistDone.add(userId);
      await unlockAchievement(userId, 'caca_capitalist');
    }
  }

  @override
  Future<bool> buySkin(String userId, String skin, int cost) async {
    try {
      // Saldo y skins se validan DENTRO de la transacción (mismo patrón que
      // buyPowerup): validar con una lectura previa permitía que dos compras
      // simultáneas dejaran el saldo en negativo.
      final userRef = _db.collection('users').doc(userId);
      int skinsAfterPurchase = 0;
      final bought = await _db.runTransaction<bool>((transaction) async {
        final snap = await transaction.get(userRef);
        if (!snap.exists) return false;

        final data = snap.data();
        final currentCoins = data?['kcoins'] as int? ?? 0;
        final unlocked = (data?['unlockedSkins'] is Iterable)
            ? (data!['unlockedSkins'] as Iterable).map((e) => e.toString()).toList()
            : <String>['💩'];

        if (currentCoins < cost || unlocked.contains(skin)) return false;

        transaction.update(userRef, {
          'kcoins': FieldValue.increment(-cost),
          'unlockedSkins': FieldValue.arrayUnion([skin]),
        });
        skinsAfterPurchase = unlocked.length + 1;
        return true;
      });

      if (!bought) return false;

      if (skinsAfterPurchase >= 3) {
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
      final userRef = _db.collection('users').doc(userId);
      return await _db.runTransaction<bool>((transaction) async {
        final snap = await transaction.get(userRef);
        if (!snap.exists) return false;

        final data = snap.data();
        final currentCoins = data?['kcoins'] as int? ?? 0;

        if (currentCoins < cost) return false;

        String dbKey = isPassive ? 'activePowerups.passive_$powerupId' : 'activePowerups.$powerupId';

        transaction.update(userRef, {
          'kcoins': FieldValue.increment(-cost),
          dbKey: true,
        });

        return true;
      });
    } catch (e) {
      debugPrint('Error en transacción de powerup: $e');
      return false;
    }
  }

  @override
  Future<void> consumePowerup(String userId, String powerupId) async {
    try {
      await _db.collection('users').doc(userId).set({
        'activePowerups': {powerupId: false},
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Error al consumir powerup: $e');
    }
  }

  @override
  Future<void> equipSkin(String userId, String skin) async {
    try {
      await _db.collection('users').doc(userId).set({
        'equippedSkin': skin,
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Error al equipar skin: $e');
    }
  }

  @override
  Future<void> unlockAchievement(String userId, String achievementId) async {
    try {
      final userRef = _db.collection('users').doc(userId);
      final snap = await userRef.get();
      final list = List<String>.from(snap.data()?['achievements'] as Iterable? ?? []);
      if (!list.contains(achievementId)) {
        await userRef.set({
          'achievements': FieldValue.arrayUnion([achievementId]),
        }, SetOptions(merge: true));
      }
    } catch (e) {
      debugPrint('Error al desbloquear logro: $e');
    }
  }
}
