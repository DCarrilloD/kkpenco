import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/content_report.dart';
import 'moderation_repository.dart';

/// Moderación simulada (Windows y tests): los bloqueos en SharedPreferences
/// (`blocked_users_<uid>`) y las denuncias en memoria.
class MockModerationRepository implements ModerationRepository {
  final _blockedController = StreamController<(String, Map<String, String>)>.broadcast();

  final List<ContentReport> _reports = [];
  final _reportsController = StreamController<List<ContentReport>>.broadcast();

  Future<Map<String, String>> _loadBlocked(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('blocked_users_$userId');
    if (raw == null) return {};
    return Map<String, String>.from(jsonDecode(raw) as Map);
  }

  Future<void> _saveBlocked(String userId, Map<String, String> blocked) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('blocked_users_$userId', jsonEncode(blocked));
    _blockedController.add((userId, blocked));
  }

  @override
  Stream<Map<String, String>> getBlockedUsers(String userId) {
    _loadBlocked(userId).then((blocked) => _blockedController.add((userId, blocked)));
    return _blockedController.stream.where((e) => e.$1 == userId).map((e) => e.$2);
  }

  @override
  Future<void> blockUser(String userId, String blockedUid, String blockedName) async {
    await _saveBlocked(userId, {...await _loadBlocked(userId), blockedUid: blockedName});
  }

  @override
  Future<void> unblockUser(String userId, String blockedUid) async {
    await _saveBlocked(userId, {...await _loadBlocked(userId)}..remove(blockedUid));
  }

  void _publishReports() => _reportsController.add(List.from(_reports));

  @override
  Future<void> sendReport(ContentReport report) async {
    _reports.removeWhere((r) => r.id == report.id);
    _reports.insert(
      0,
      ContentReport(
        reporterUid: report.reporterUid,
        reportedUid: report.reportedUid,
        reportedName: report.reportedName,
        reason: report.reason,
        messageId: report.messageId,
        content: report.content,
        imageUrl: report.imageUrl,
        timestamp: DateTime.now(),
      ),
    );
    _publishReports();
  }

  @override
  Stream<List<ContentReport>> getReports() {
    Future.microtask(_publishReports);
    return _reportsController.stream;
  }

  @override
  Future<void> dismissReport(String reportId) async {
    _reports.removeWhere((r) => r.id == reportId);
    _publishReports();
  }
}
