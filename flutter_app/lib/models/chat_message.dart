import 'package:cloud_firestore/cloud_firestore.dart';

class ChatMessage {
  final String id;
  final String userId;
  final String displayName;
  final String content;
  final DateTime timestamp;
  final String type; // 'text', 'share_poop', 'image', 'system'
  final Map<String, List<String>> reactions; // emoji -> list of userIds
  final Map<String, dynamic>? metadata; // Para guardar datos del evento compartido o url de foto
  final String? senderUid; // uid real del emisor cuando userId es 'system' (exigido por las reglas)

  ChatMessage({
    required this.id,
    required this.userId,
    required this.displayName,
    required this.content,
    required this.timestamp,
    this.type = 'text',
    this.reactions = const {},
    this.metadata,
    this.senderUid,
  });

  ChatMessage copyWith({
    Map<String, dynamic>? metadata,
    String? senderUid,
  }) {
    return ChatMessage(
      id: id,
      userId: userId,
      displayName: displayName,
      content: content,
      timestamp: timestamp,
      type: type,
      reactions: reactions,
      metadata: metadata ?? this.metadata,
      senderUid: senderUid ?? this.senderUid,
    );
  }

  factory ChatMessage.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final reactionsData = data['reactions'] as Map<String, dynamic>? ?? {};
    final reactionsMap = Map<String, List<String>>.from(
      reactionsData.map(
        (key, value) => MapEntry(
          key,
          List<String>.from(value is List ? value : []),
        ),
      ),
    );

    return ChatMessage(
      id: doc.id,
      userId: data['userId'] as String? ?? '',
      displayName: data['username'] as String? ?? 'Desconocido',
      content: data['content'] as String? ?? '',
      timestamp: (data['timestamp'] as Timestamp).toDate(),
      type: data['type'] as String? ?? 'text',
      reactions: reactionsMap,
      metadata: data['metadata'] as Map<String, dynamic>?,
      senderUid: data['senderUid'] as String?,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'userId': userId,
      'username': displayName,
      'content': content,
      'timestamp': Timestamp.fromDate(timestamp),
      'type': type,
      'reactions': reactions.map((key, value) => MapEntry(key, value)),
      if (metadata != null) 'metadata': metadata,
      if (senderUid != null) 'senderUid': senderUid,
    };
  }
}
