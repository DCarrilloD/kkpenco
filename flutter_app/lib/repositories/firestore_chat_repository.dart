import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart' show XFile;

import '../models/chat_message.dart';
import 'chat_repository.dart';
import 'economy_repository.dart';

/// Chat sobre las colecciones `chat` y `typing` de Firestore. Las fotos se
/// suben a Storage (`chat_images/<uid>/`).
class FirestoreChatRepository implements ChatRepository {
  FirestoreChatRepository({
    required this.economy,
    required this.currentUserId,
    required this.isAdmin,
  });

  final EconomyRepository economy;

  /// Uid de la sesión actual (null sin sesión).
  final String? Function() currentUserId;

  /// Si [uid] tiene el rol de admin (puede borrar mensajes ajenos).
  final Future<bool> Function(String uid) isAdmin;

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  CollectionReference<ChatMessage> get _chatRef => _db.collection('chat').withConverter<ChatMessage>(
        fromFirestore: (snapshot, _) => ChatMessage.fromFirestore(snapshot),
        toFirestore: (msg, _) => msg.toFirestore(),
      );

  @override
  Stream<List<ChatMessage>> getChatMessages({int limit = 50}) {
    return _chatRef
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => doc.data())
            .toList()
            .reversed // Para que se muestren en orden cronológico en la pantalla
            .toList());
  }

  @override
  Future<void> sendChatMessage(ChatMessage message) async {
    // Los mensajes de sistema van firmados con el uid real del emisor:
    // las reglas de Firestore exigen senderUid == request.auth.uid
    var messageToSend = message;
    if (message.userId == 'system' && message.senderUid == null) {
      messageToSend = message.copyWith(senderUid: currentUserId());
    }

    // Subir la foto a Storage y guardar la URL de descarga: la ruta local
    // solo existe en el dispositivo del emisor
    final localPath = message.metadata?['imagePath'] as String?;
    if (message.type == 'image' && localPath != null && !localPath.startsWith('http')) {
      final storageRef = FirebaseStorage.instance
          .ref('chat_images/${message.userId}/${DateTime.now().millisecondsSinceEpoch}.jpg');
      // Bytes y no putFile: en web la ruta es una URL blob:, no un archivo
      await storageRef.putData(
        await XFile(localPath).readAsBytes(),
        SettableMetadata(contentType: 'image/jpeg'),
      );
      final downloadUrl = await storageRef.getDownloadURL();
      messageToSend = messageToSend.copyWith(
        metadata: {...messageToSend.metadata!, 'imagePath': downloadUrl},
      );
    }

    await _chatRef.add(messageToSend);
    if (message.type == 'share_poop') {
      await economy.grantChatReward(message.userId, ChatReward.share);
      await economy.unlockAchievement(message.userId, 'socializer');
    }
    if (message.type == 'image') {
      await economy.grantChatReward(message.userId, ChatReward.photo);
      final userRef = _db.collection('users').doc(message.userId);
      await userRef.set({
        'photoCount': FieldValue.increment(1),
      }, SetOptions(merge: true));
      final userSnap = await userRef.get();
      final count = userSnap.data()?['photoCount'] as int? ?? 0;
      if (count >= 5) {
        await economy.unlockAchievement(message.userId, 'toilet_photo');
      }
    }
  }

  @override
  Future<void> deleteChatMessage(String messageId) async {
    final userId = currentUserId();
    if (userId == null) {
      throw Exception("Usuario no autenticado.");
    }

    final docRef = _db.collection('chat').doc(messageId);
    final doc = await docRef.get();
    if (!doc.exists) {
      throw Exception("El mensaje no existe.");
    }

    final data = doc.data() as Map<String, dynamic>;
    final senderId = data['userId'] ?? '';

    if (senderId == userId || await isAdmin(userId)) {
      await docRef.delete();
    } else {
      throw Exception("No tienes permisos para eliminar este mensaje.");
    }
  }

  @override
  Future<void> reactToMessage(String messageId, String emoji, String userId) async {
    bool shouldUnlockCritic = false;
    bool wasAdded = false;
    final docRef = _db.collection('chat').doc(messageId);
    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists) return;
      final data = snapshot.data() as Map<String, dynamic>;
      final reactionsData = data['reactions'] as Map<String, dynamic>? ?? {};

      final currentList = List<String>.from(reactionsData[emoji] as Iterable? ?? []);
      final bool isAdding = !currentList.contains(userId);
      wasAdded = isAdding;
      if (currentList.contains(userId)) {
        currentList.remove(userId);
      } else {
        currentList.add(userId);
      }

      // Sin reacciones de ese emoji se borra la clave (como en mock): una
      // lista vacía pintaba un chip «👍 0» en el chat.
      if (currentList.isEmpty) {
        reactionsData.remove(emoji);
      } else {
        reactionsData[emoji] = currentList;
      }
      transaction.update(docRef, {'reactions': reactionsData});

      if (isAdding) {
        final userRef = _db.collection('users').doc(userId);
        final userSnap = await transaction.get(userRef);
        int currentCount = 0;
        if (userSnap.exists) {
          currentCount = userSnap.data()?['reactionsCount'] as int? ?? 0;
        }
        final newCount = currentCount + 1;
        transaction.set(userRef, {
          'reactionsCount': newCount,
        }, SetOptions(merge: true));

        if (newCount >= 10) {
          shouldUnlockCritic = true;
        }
      }
    });

    if (wasAdded) {
      await economy.grantChatReward(userId, ChatReward.reaction);
    }
    if (shouldUnlockCritic) {
      await economy.unlockAchievement(userId, 'critic');
    }
  }

  @override
  Future<void> setTypingStatus(String userId, String username, bool isTyping) async {
    final docRef = _db.collection('typing').doc(userId);
    if (isTyping) {
      await docRef.set({
        'username': username,
        'timestamp': FieldValue.serverTimestamp(),
      });
    } else {
      await docRef.delete();
    }
  }

  @override
  Stream<Map<String, String>> getTypingUsers() {
    // Combina los snapshots de Firestore con un tick periódico para reevaluar el
    // filtro de frescura (8 s) aunque no llegue un snapshot nuevo: si alguien
    // cierra la app con typing=true, su doc queda huérfano y de otro modo los
    // demás lo verían "escribiendo…" hasta que otro evento disparase un snapshot.
    QuerySnapshot<Map<String, dynamic>>? lastSnap;

    Map<String, String> build() {
      final map = <String, String>{};
      final snap = lastSnap;
      if (snap == null) return map;
      for (var doc in snap.docs) {
        final timestamp = doc.data()['timestamp'] as Timestamp?;
        if (timestamp != null &&
            DateTime.now().difference(timestamp.toDate()).inSeconds < 8) {
          map[doc.id] = doc.data()['username'] as String? ?? 'Usuario';
        }
      }
      return map;
    }

    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? sub;
    Timer? ticker;
    late final StreamController<Map<String, String>> controller;
    controller = StreamController<Map<String, String>>(
      onListen: () {
        sub = _db.collection('typing').snapshots().listen((snap) {
          lastSnap = snap;
          controller.add(build());
        }, onError: controller.addError);
        ticker = Timer.periodic(const Duration(seconds: 3), (_) {
          if (lastSnap != null) controller.add(build());
        });
      },
      onCancel: () async {
        await sub?.cancel();
        ticker?.cancel();
      },
    );
    return controller.stream;
  }
}
