import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_user.dart';
import '../models/event.dart';
import 'chat_repository.dart';
import 'duel_repository.dart';
import 'economy_repository.dart';

/// Duelos simulados (Windows y tests). Los duelos viven solo en memoria; los
/// contadores de duelos completados y de empujones se guardan en
/// SharedPreferences (`duels_completed_<uid>` y `nudge_count_<uid>`).
class MockDuelRepository implements DuelRepository {
  MockDuelRepository({
    required this.economy,
    required this.chat,
    required this.currentUser,
  });

  final EconomyRepository economy;
  final ChatRepository chat;

  /// Usuario de la sesión actual (null sin sesión).
  final AppUser? Function() currentUser;

  final List<Map<String, dynamic>> _duels = [];
  final _duelsController = StreamController<List<Map<String, dynamic>>>.broadcast();

  void _publish() => _duelsController.add(List.from(_duels));

  /// Duelos terminados por [userId]; lo usan los logros del modo simulado.
  Future<int> completedDuels(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt('duels_completed_$userId') ?? 0;
  }

  @override
  Stream<List<Map<String, dynamic>>> getActiveDuels(String userId) {
    Future.microtask(_publish);
    return _duelsController.stream.map(
      (duels) => duels.where(isDuelVisible).toList(),
    );
  }

  @override
  Future<void> sendDuelChallenge(String targetUid, String targetUsername) async {
    final user = currentUser();
    if (user == null) return;

    _duels.add({
      'id': 'duel_${DateTime.now().millisecondsSinceEpoch}',
      'challengerId': user.uid,
      'challengerName': user.displayName,
      'challengedId': targetUid,
      'challengedName': targetUsername,
      'startDate': DateTime.now(),
      'endDate': DateTime.now().add(duelDuration),
      'challengerCount': 0,
      'challengedCount': 0,
      'status': 'pending',
      'participants': [user.uid, targetUid],
    });
    _publish();

    await chat.sendChatMessage(DuelMessages.challenge(user.displayName, targetUsername));
  }

  @override
  Future<void> acceptDuelChallenge(String duelId) async {
    for (final d in _duels) {
      if (d['id'] == duelId) {
        d['status'] = 'active';
        d['startDate'] = DateTime.now();
        d['endDate'] = DateTime.now().add(duelDuration);
        _publish();

        await chat.sendChatMessage(DuelMessages.started(d));
        break;
      }
    }
  }

  @override
  Future<void> sendNudge(String targetUid, String targetUsername, int streak) async {
    final user = currentUser();
    if (user == null) return;

    await chat.sendChatMessage(DuelMessages.nudge(user.displayName, targetUsername, streak));

    final prefs = await SharedPreferences.getInstance();
    final countKey = 'nudge_count_${user.uid}';
    final count = (prefs.getInt(countKey) ?? 0) + 1;
    await prefs.setInt(countKey, count);
    if (count >= 10) {
      await economy.unlockAchievement(user.uid, 'nudge_master');
    }
  }

  @override
  Future<void> scoreNewEvent(String userId, {DateTime? now}) async {
    try {
      final at = now ?? DateTime.now();
      for (final d in _duels) {
        if (d['status'] != 'active' || !(d['participants'] as List).contains(userId)) continue;
        final endDate = d['endDate'];
        final expired = endDate is DateTime && endDate.isBefore(at);

        // El punto del evento actual solo cuenta si el duelo sigue vivo
        if (!expired) {
          if (d['challengerId'] == userId) {
            d['challengerCount'] = (d['challengerCount'] as int) + 1;
          } else if (d['challengedId'] == userId) {
            d['challengedCount'] = (d['challengedCount'] as int) + 1;
          }
        }

        final chCount = d['challengerCount'] as int;
        final cdCount = d['challengedCount'] as int;
        if (!expired && chCount < duelTargetScore && cdCount < duelTargetScore) continue;

        d['status'] = 'finished';
        d['finishedAt'] = DateTime.now();

        final winner = duelWinner(d, chCount, cdCount);
        if (winner.id != null) {
          await economy.unlockAchievement(winner.id!, 'duelist');
        }

        // Duelos completados de cada participante
        final prefs = await SharedPreferences.getInstance();
        for (final pId in d['participants'] as List) {
          final key = 'duels_completed_$pId';
          final count = (prefs.getInt(key) ?? 0) + 1;
          await prefs.setInt(key, count);
          if (count >= 5) {
            await economy.unlockAchievement(pId as String, 'duel_master');
          }
        }

        await chat.sendChatMessage(DuelMessages.finished(d, winner.name, chCount, cdCount));
      }
      _publish();
    } catch (e) {
      debugPrint('Error al actualizar contadores de duelos: $e');
    }
  }

  @override
  Future<void> revertEventPoint(KKEvent event) async {
    try {
      for (final d in _duels) {
        if (d['status'] != 'active' || !(d['participants'] as List).contains(event.userId)) continue;
        if (!duelCountedEvent(d['startDate'] as DateTime?, d['endDate'] as DateTime?, event.timestamp)) continue;
        final field = d['challengerId'] == event.userId ? 'challengerCount' : 'challengedCount';
        final count = d[field] as int? ?? 0;
        if (count > 0) d[field] = count - 1;
      }
      _publish();
    } catch (e) {
      debugPrint('Error al retirar el punto de duelo: $e');
    }
  }
}
