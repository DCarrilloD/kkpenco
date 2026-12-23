import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/content_report.dart';
import '../services/database_service.dart';
import '../utils/error_messages.dart';

/// Las denuncias sin revisar (solo admin): borrar el mensaje denunciado o
/// descartar la denuncia.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final _dbService = DatabaseService();
  late final Stream<List<ContentReport>> _reportsStream = _dbService.getReports();

  Future<void> _resolve(ContentReport report, {required bool deleteMessage}) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (deleteMessage) {
        await _dbService.deleteChatMessage(report.messageId!);
      }
      await _dbService.dismissReport(report.id);
      messenger.showSnackBar(
        SnackBar(
          content: Text(deleteMessage ? 'Mensaje borrado.' : 'Denuncia descartada.'),
          backgroundColor: Colors.green[800],
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(mensajeDeError(e)), backgroundColor: Colors.redAccent),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Denuncias')),
      body: SafeArea(
        child: StreamBuilder<List<ContentReport>>(
          stream: _reportsStream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Text(
                  mensajeDeError(snapshot.error!),
                  style: const TextStyle(color: Colors.redAccent),
                ),
              );
            }
            final reports = snapshot.data;
            if (reports == null) return const Center(child: CircularProgressIndicator());
            if (reports.isEmpty) {
              return const Center(
                child: Text('No hay denuncias pendientes.', style: TextStyle(color: Colors.grey)),
              );
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final report in reports)
                  _ReportCard(
                    report: report,
                    onDeleteMessage: () => _resolve(report, deleteMessage: true),
                    onDismiss: () => _resolve(report, deleteMessage: false),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  final ContentReport report;
  final VoidCallback onDeleteMessage;
  final VoidCallback onDismiss;

  const _ReportCard({
    required this.report,
    required this.onDeleteMessage,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final timestamp = report.timestamp;
    final imageUrl = report.imageUrl;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              report.messageId == null ? 'Usuario: ${report.reportedName}' : 'Mensaje de ${report.reportedName}',
              style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              [
                report.reason,
                if (timestamp != null) DateFormat('dd/MM HH:mm').format(timestamp),
              ].join(' · '),
              style: const TextStyle(color: Colors.orangeAccent, fontSize: 12),
            ),
            if (report.content != null) ...[
              const SizedBox(height: 12),
              Text(report.content!, style: const TextStyle(color: Colors.white70)),
            ],
            if (imageUrl != null && imageUrl.startsWith('http')) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: CachedNetworkImage(
                  imageUrl: imageUrl,
                  width: 180,
                  height: 180,
                  fit: BoxFit.cover,
                  errorWidget: (context, url, error) =>
                      const Icon(Icons.broken_image_rounded, color: Colors.grey),
                ),
              ),
            ],
            const SizedBox(height: 12),
            // Uid para buscar la cuenta en la consola de Firebase si hay que
            // expulsarla: la app no puede hacerlo
            SelectableText(
              'UID: ${report.reportedUid}',
              style: const TextStyle(color: Colors.grey, fontSize: 11),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: onDismiss,
                  child: const Text('Descartar', style: TextStyle(color: Colors.grey)),
                ),
                if (report.messageId != null)
                  TextButton(
                    onPressed: onDeleteMessage,
                    child: const Text('Borrar mensaje', style: TextStyle(color: Colors.redAccent)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
