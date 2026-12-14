import 'package:flutter/material.dart';

import '../models/monthly_stat.dart';

/// Barras con las KKs de un usuario mes a mes (12 meses). Los datos vienen de
/// `monthly_stats`, que cubre todo su historial.
class MonthlyEvolutionChart extends StatelessWidget {
  /// Meses con datos del usuario (los que faltan cuentan como 0).
  final List<MonthlyStat> stats;

  /// Año a mostrar, de enero a diciembre; null = los últimos 12 meses.
  final int? year;

  /// Fecha de referencia para los últimos 12 meses (los tests la fijan).
  final DateTime? now;

  const MonthlyEvolutionChart({
    super.key,
    required this.stats,
    this.year,
    this.now,
  });

  // Una sola serie: un solo color, del ámbar del panel (contraste ≥ 3:1
  // sobre el fondo oscuro). Los textos van en gris o blanco, no en este color.
  static const Color _barColor = Color(0xFFFFA000);
  static const double _plotHeight = 96;
  static const double _labelFontSize = 11;
  // Alto de línea fijo para poder reservar el hueco exacto de la etiqueta
  static const double _labelLineHeight = 1.2;
  static const List<String> _monthNames = [
    'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio',
    'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
  ];
  static const List<String> _initials = [
    'E', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D',
  ];

  /// Los 12 meses que se pintan, en orden y con 0 en los que no tienen datos.
  static List<MonthlyStat> slots(
    List<MonthlyStat> stats, {
    int? year,
    required DateTime now,
  }) {
    final byMonth = {for (final s in stats) s.month: s};
    // DateTime normaliza los meses fuera de rango (p. ej. el -3 del año pasado)
    final first = year != null ? DateTime(year) : DateTime(now.year, now.month - 11);
    return List.generate(12, (i) {
      final key = MonthlyStat.keyOf(DateTime(first.year, first.month + i));
      return byMonth[key] ?? MonthlyStat(month: key, count: 0, weightGrams: 0);
    });
  }

  static String _kg(double grams) => '${(grams / 1000).toStringAsFixed(1)} kg';

  @override
  Widget build(BuildContext context) {
    final months = slots(stats, year: year, now: now ?? DateTime.now());
    final total = months.fold<int>(0, (sum, m) => sum + m.count);
    final totalGrams = months.fold<double>(0, (sum, m) => sum + m.weightGrams);
    final maxCount = months.fold<int>(0, (top, m) => m.count > top ? m.count : top);
    // Etiqueta directa solo en el mes más alto; el resto, en el tooltip
    final peak = months.indexWhere((m) => m.count == maxCount);
    final period = year != null ? 'Total $year' : 'Últimos 12 meses';
    // Hueco encima de las barras para la etiqueta del pico (una línea) y su
    // separación; crece con el tamaño de texto del sistema (accesibilidad)
    final labelSlot = (MediaQuery.textScalerOf(context).scale(_labelFontSize) *
                _labelLineHeight)
            .ceilToDouble() +
        2;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '$period: $total KK · ${_kg(totalGrams)}',
          style: TextStyle(color: Colors.grey[400], fontSize: 12),
        ),
        const SizedBox(height: 12),
        if (total == 0)
          Text(
            'Sin registros en este periodo.',
            style: TextStyle(color: Colors.grey[600], fontSize: 12),
          )
        else ...[
          SizedBox(
            height: _plotHeight + labelSlot,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < months.length; i++)
                  Expanded(
                    child: _bar(months[i], maxCount, showValue: i == peak),
                  ),
              ],
            ),
          ),
          // Línea base discreta, con las iniciales de los meses debajo
          Container(height: 1, color: Colors.grey[800]),
          const SizedBox(height: 4),
          Row(
            children: [
              for (final m in months)
                Expanded(
                  child: Text(
                    _initials[m.monthNumber - 1],
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey[500], fontSize: 10),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _bar(MonthlyStat m, int maxCount, {required bool showValue}) {
    final height = _plotHeight * m.count / maxCount;
    return Tooltip(
      message: '${_monthNames[m.monthNumber - 1]} ${m.year}: '
          '${m.count} KK · ${_kg(m.weightGrams)}',
      triggerMode: TooltipTriggerMode.tap,
      // Toda la columna recibe el toque, no solo la barra
      child: ColoredBox(
        color: Colors.transparent,
        child: Padding(
          // 2 px de separación entre barras
          padding: const EdgeInsets.symmetric(horizontal: 1),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (showValue) ...[
                Text(
                  '${m.count}',
                  // Siempre una línea: si no cabe en la columna, sobresale
                  // por encima de las vecinas, que son más bajas
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: _labelFontSize,
                    height: _labelLineHeight,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
              ],
              Container(
                width: double.infinity,
                height: height,
                decoration: const BoxDecoration(
                  color: _barColor,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
