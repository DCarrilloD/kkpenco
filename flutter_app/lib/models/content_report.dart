import 'package:cloud_firestore/cloud_firestore.dart';

/// Motivos que se pueden elegir al denunciar. Las reglas de Firestore solo
/// admiten estos textos.
const List<String> reportReasons = [
  'Acoso o insultos',
  'Contenido sexual o violento',
  'Odio o discriminación',
  'Spam o engaño',
  'Otro motivo',
];

/// Denuncia de un mensaje del chat o, sin [messageId], de un usuario. Guarda
/// una copia del mensaje para que el admin pueda juzgarlo aunque su autor lo
/// borre.
class ContentReport {
  final String reporterUid;
  final String reportedUid;
  final String reportedName;
  final String reason;
  final String? messageId;
  final String? content;
  final String? imageUrl;

  /// La pone el servidor: null mientras no llega.
  final DateTime? timestamp;

  ContentReport({
    required this.reporterUid,
    required this.reportedUid,
    required this.reportedName,
    required this.reason,
    this.messageId,
    this.content,
    this.imageUrl,
    this.timestamp,
  });

  /// Una por denunciante y mensaje (o usuario): repetirla cambia el motivo.
  String get id => '${reporterUid}_${messageId ?? 'user_$reportedUid'}';

  factory ContentReport.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data()!;
    return ContentReport(
      reporterUid: data['reporterUid'] as String? ?? '',
      reportedUid: data['reportedUid'] as String? ?? '',
      reportedName: data['reportedName'] as String? ?? 'Desconocido',
      reason: data['reason'] as String? ?? '',
      messageId: data['messageId'] as String?,
      content: data['content'] as String?,
      imageUrl: data['imageUrl'] as String?,
      timestamp: (data['timestamp'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toFirestore() => {
        'reporterUid': reporterUid,
        'reportedUid': reportedUid,
        'reportedName': reportedName,
        'reason': reason,
        if (messageId != null) 'messageId': messageId,
        if (content != null) 'content': content,
        if (imageUrl != null) 'imageUrl': imageUrl,
        'timestamp': FieldValue.serverTimestamp(),
      };
}
