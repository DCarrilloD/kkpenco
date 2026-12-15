import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/chat_message.dart';
import 'chat_repository.dart';
import 'economy_repository.dart';

/// Chat simulado (Windows y tests): mensajes en memoria, guardados en
/// SharedPreferences (`mock_chat`) para que sobrevivan a un reinicio.
class MockChatRepository implements ChatRepository {
  MockChatRepository({required this.economy, required this.currentUserId});

  final EconomyRepository economy;

  /// Uid de la sesión actual (null sin sesión).
  final String? Function() currentUserId;

  final List<ChatMessage> _messages = [
    ChatMessage(id: 'c1', userId: 'user_2', displayName: 'Carlos', content: '¿Quién va ganando hoy?', timestamp: DateTime.now().subtract(const Duration(minutes: 10))),
    ChatMessage(id: 'c2', userId: 'user_3', displayName: 'Elena', content: '¡Yo llevo 2 hoy!', timestamp: DateTime.now().subtract(const Duration(minutes: 8))),
    ChatMessage(id: 'c3', userId: 'mock_uid', displayName: 'David', content: 'Jajaja qué locura, yo acabo de registrar una Jurásica.', timestamp: DateTime.now().subtract(const Duration(minutes: 5))),
  ];
  final _messagesController = StreamController<List<ChatMessage>>.broadcast();

  // Presencia de escritura
  final Map<String, String> _typingUsers = {};
  final _typingController = StreamController<Map<String, String>>.broadcast();

  static List<dynamic> _parseJsonBackground(String rawJson) {
    return jsonDecode(rawJson) as List<dynamic>;
  }

  /// Recupera los mensajes guardados por una sesión anterior. Lo llama
  /// `DatabaseService` al cargar el resto de datos simulados.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final chatJson = prefs.getString('mock_chat');
      if (chatJson != null) {
        final List<dynamic> list = await compute(_parseJsonBackground, chatJson);
        _messages.clear();
        _messages.addAll(list.map((m) => ChatMessage(
          id: m['id'] as String? ?? '',
          userId: m['userId'] as String? ?? '',
          displayName: m['username'] as String? ?? '',
          content: m['content'] as String? ?? '',
          timestamp: DateTime.tryParse(m['timestamp'] as String? ?? '') ?? DateTime.now(),
          type: m['type'] as String? ?? 'text',
          reactions: Map<String, List<String>>.from(
            (m['reactions'] as Map<String, dynamic>? ?? {}).map(
              (k, v) => MapEntry(k, List<String>.from(v as Iterable? ?? [])),
            ),
          ),
          metadata: m['metadata'] as Map<String, dynamic>?,
        )));
        _messagesController.add(List.from(_messages));
      }
    } catch (e) {
      debugPrint('Error al cargar el chat simulado: $e');
    }
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final chatJson = jsonEncode(_messages.map((m) => {
        'id': m.id,
        'userId': m.userId,
        'username': m.displayName,
        'content': m.content,
        'timestamp': m.timestamp.toIso8601String(),
        'type': m.type,
        'reactions': m.reactions,
        'metadata': m.metadata,
      }).toList());
      await prefs.setString('mock_chat', chatJson);
    } catch (e) {
      debugPrint('Error al guardar el chat simulado: $e');
    }
  }

  @override
  Stream<List<ChatMessage>> getChatMessages({int limit = 50}) {
    Future.microtask(() => _messagesController.add(List.from(_messages)));
    // Respetar el limit como la query real: los últimos N en orden cronológico
    return _messagesController.stream.map((messages) =>
        messages.length <= limit ? messages : messages.sublist(messages.length - limit));
  }

  @override
  Future<void> sendChatMessage(ChatMessage message) async {
    final newMockMsg = ChatMessage(
      id: 'msg_${DateTime.now().millisecondsSinceEpoch}',
      userId: message.userId,
      displayName: message.displayName,
      content: message.content,
      timestamp: message.timestamp,
      type: message.type,
      reactions: message.reactions,
      metadata: message.metadata,
    );
    _messages.add(newMockMsg);
    _messagesController.add(List.from(_messages));
    _save();

    if (message.type == 'share_poop') {
      await economy.grantChatReward(message.userId, ChatReward.share);
      await economy.unlockAchievement(message.userId, 'socializer');
    }
    if (message.type == 'image') {
      await economy.grantChatReward(message.userId, ChatReward.photo);
      final prefs = await SharedPreferences.getInstance();
      final count = (prefs.getInt('photo_count_${message.userId}') ?? 0) + 1;
      await prefs.setInt('photo_count_${message.userId}', count);
      if (count >= 5) {
        await economy.unlockAchievement(message.userId, 'toilet_photo');
      }
    }
  }

  @override
  Future<void> deleteChatMessage(String messageId) async {
    if (currentUserId() == null) {
      throw Exception("Usuario no autenticado.");
    }
    _messages.removeWhere((m) => m.id == messageId);
    _messagesController.add(List.from(_messages));
    _save();
  }

  @override
  Future<void> reactToMessage(String messageId, String emoji, String userId) async {
    for (var msg in _messages) {
      if (msg.id == messageId) {
        final currentList = List<String>.from(msg.reactions[emoji] ?? []);
        bool isAdding = false;
        if (currentList.contains(userId)) {
          currentList.remove(userId);
        } else {
          currentList.add(userId);
          isAdding = true;
        }
        final newReactions = Map<String, List<String>>.from(msg.reactions);
        if (currentList.isEmpty) {
          newReactions.remove(emoji);
        } else {
          newReactions[emoji] = currentList;
        }
        final newMsg = ChatMessage(
          id: msg.id,
          userId: msg.userId,
          displayName: msg.displayName,
          content: msg.content,
          timestamp: msg.timestamp,
          type: msg.type,
          reactions: newReactions,
          metadata: msg.metadata,
        );
        final idx = _messages.indexOf(msg);
        _messages[idx] = newMsg;
        _messagesController.add(List.from(_messages));

        if (isAdding) {
          await economy.grantChatReward(userId, ChatReward.reaction);
          final prefs = await SharedPreferences.getInstance();
          final countKey = 'reaction_count_$userId';
          final count = (prefs.getInt(countKey) ?? 0) + 1;
          await prefs.setInt(countKey, count);
          if (count >= 10) {
            await economy.unlockAchievement(userId, 'critic');
          }
        }
        _save();
        break;
      }
    }
  }

  @override
  Future<void> setTypingStatus(String userId, String username, bool isTyping) async {
    if (isTyping) {
      _typingUsers[userId] = username;
    } else {
      _typingUsers.remove(userId);
    }
    _typingController.add(Map.from(_typingUsers));
  }

  @override
  Stream<Map<String, String>> getTypingUsers() {
    Future.microtask(() => _typingController.add(Map.from(_typingUsers)));
    return _typingController.stream;
  }
}
