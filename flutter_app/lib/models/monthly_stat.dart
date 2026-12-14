import 'dart:math';

import 'event.dart';

/// Totales de un usuario en un mes: el doc `users/{uid}/monthly_stats/{YYYY-MM}`
/// que mantienen addEvent, deleteEvent e importBackupEvents.
class MonthlyStat {
  /// Mes en formato `YYYY-MM` (también es el ID del documento).
  final String month;
  final int count;
  final double weightGrams;

  const MonthlyStat({
    required this.month,
    required this.count,
    required this.weightGrams,
  });

  /// Número del mes (1-12).
  int get monthNumber => int.parse(month.substring(5, 7));

  int get year => int.parse(month.substring(0, 4));

  /// Clave `YYYY-MM` del mes de [date]: la misma con la que se escriben los docs.
  static String keyOf(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}';

  static final RegExp _keyPattern = RegExp(r'^\d{4}-(0[1-9]|1[0-2])$');

  /// Lee un doc de `monthly_stats`; null si su ID no es un mes. Borrar resta
  /// con increment(-1), así que un desajuste antiguo podría dejar negativos:
  /// se acotan a 0.
  static MonthlyStat? fromDoc(String id, Map<String, dynamic> data) {
    if (!_keyPattern.hasMatch(id)) return null;
    return MonthlyStat(
      month: id,
      count: max(0, (data['count'] as num?)?.toInt() ?? 0),
      weightGrams: max(0.0, (data['estimatedWeight'] as num?)?.toDouble() ?? 0.0),
    );
  }

  /// Agrega [events] por mes, en orden cronológico. El modo simulación no
  /// guarda `monthly_stats`: las calcula así a partir de sus eventos.
  static List<MonthlyStat> fromEvents(Iterable<KKEvent> events) {
    final counts = <String, int>{};
    final weights = <String, double>{};
    for (final e in events) {
      final key = keyOf(e.timestamp);
      counts[key] = (counts[key] ?? 0) + 1;
      weights[key] = (weights[key] ?? 0) + e.estimatedWeight;
    }
    return [
      for (final key in counts.keys.toList()..sort())
        MonthlyStat(month: key, count: counts[key]!, weightGrams: weights[key]!),
    ];
  }
}
