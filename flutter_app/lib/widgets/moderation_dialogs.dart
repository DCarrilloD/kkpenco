import 'package:flutter/material.dart';

import '../models/chat_message.dart';
import '../models/content_report.dart';
import '../services/auth_service.dart';
import '../services/database_service.dart';
import '../utils/error_messages.dart';

const _dialogColor = Color(0xFF1E1E1E);

/// Ejecuta [action] y avisa del resultado.
Future<void> _runAndNotify(
  BuildContext context,
  Future<void> Function() action,
  String successMessage,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    messenger.showSnackBar(SnackBar(content: Text(successMessage), backgroundColor: Colors.green));
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text(mensajeDeError(e)), backgroundColor: Colors.redAccent),
    );
  }
}

/// Pide el motivo y denuncia al admin [message] o, sin él, al usuario [uid].
Future<void> reportToAdmin(
  BuildContext context, {
  required String uid,
  required String name,
  ChatMessage? message,
}) async {
  final reporter = AuthService().currentUser;
  if (reporter == null) return;

  final reason = await showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      backgroundColor: _dialogColor,
      title: Text(
        message == null ? '¿Por qué denuncias a $name?' : '¿Por qué denuncias este mensaje?',
        style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
      ),
      children: [
        for (final reason in reportReasons)
          SimpleDialogOption(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            onPressed: () => Navigator.pop(context, reason),
            child: Text(reason, style: const TextStyle(color: Colors.white)),
          ),
      ],
    ),
  );
  if (reason == null || !context.mounted) return;

  await _runAndNotify(
    context,
    () => DatabaseService().sendReport(ContentReport(
      reporterUid: reporter.uid,
      reportedUid: uid,
      reportedName: name,
      reason: reason,
      messageId: message?.id,
      content: message?.content,
      imageUrl: message?.metadata?['imagePath'] as String?,
    )),
    'Denuncia enviada. El administrador la revisará.',
  );
}

/// Pide confirmación y bloquea al usuario [uid].
Future<void> confirmBlockUser(
  BuildContext context, {
  required String uid,
  required String name,
}) async {
  final me = AuthService().currentUser;
  if (me == null) return;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: _dialogColor,
      title: Text('¿Bloquear a $name?', style: const TextStyle(color: Colors.white, fontSize: 18)),
      content: const Text(
        'Dejarás de ver sus mensajes y retos y de recibir sus avisos. No se le notificará. '
        'Puedes desbloquearlo en Perfil → Privacidad y normas.',
        style: TextStyle(color: Colors.white70),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar', style: TextStyle(color: Colors.grey)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Bloquear', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;

  await _runAndNotify(
    context,
    () => DatabaseService().blockUser(me.uid, uid, name),
    'Has bloqueado a $name.',
  );
}

Future<void> unblockUser(BuildContext context, {required String uid, required String name}) async {
  final me = AuthService().currentUser;
  if (me == null) return;
  await _runAndNotify(
    context,
    () => DatabaseService().unblockUser(me.uid, uid),
    'Has desbloqueado a $name.',
  );
}

/// Las opciones de moderación de un usuario (al tocar su nombre en el ranking).
Future<void> showUserOptions(
  BuildContext context, {
  required String uid,
  required String name,
  required bool isBlocked,
}) async {
  final action = await showDialog<Future<void> Function()>(
    context: context,
    builder: (dialogContext) => SimpleDialog(
      backgroundColor: _dialogColor,
      title: Text(name, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
      children: [
        ListTile(
          leading: const Icon(Icons.flag_rounded, color: Colors.orangeAccent),
          title: const Text('Denunciar usuario'),
          onTap: () => Navigator.pop(dialogContext, () => reportToAdmin(context, uid: uid, name: name)),
        ),
        ListTile(
          leading: const Icon(Icons.block_rounded, color: Colors.redAccent),
          title: Text(isBlocked ? 'Desbloquear' : 'Bloquear'),
          onTap: () => Navigator.pop(
            dialogContext,
            () => isBlocked
                ? unblockUser(context, uid: uid, name: name)
                : confirmBlockUser(context, uid: uid, name: name),
          ),
        ),
      ],
    ),
  );
  if (action != null && context.mounted) await action();
}
