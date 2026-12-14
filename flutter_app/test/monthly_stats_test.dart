import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kkpenco/models/event.dart';
import 'package:kkpenco/models/monthly_stat.dart';
import 'package:kkpenco/screens/stats_panel_screen.dart';
import 'package:kkpenco/services/auth_service.dart';
import 'package:kkpenco/services/database_service.dart';
import 'package:kkpenco/widgets/monthly_evolution_chart.dart';

/// ARQ-3 del plan de desarrollo: `monthly_stats` se escribía y nadie la
/// leía; ahora alimenta la evolución mensual del panel de estadísticas.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    useMockData = true;
    SharedPreferences.setMockInitialValues({});
    DatabaseService.invalidateGroupEventsCache();
  });

  KKEvent buildEvent(String userId, DateTime when, double grams) => KKEvent(
        id: '',
        userId: userId,
        displayName: 'Mensual',
        timestamp: when,
        duration: 300,
        consistency: Consistency.normal,
        color: PoopColor.cafe,
        location: LocationTag.casa,
        difficulty: 3,
        estimatedWeight: grams,
      );

  group('MonthlyStat', () {
    test('la clave del mes lleva el mes con dos cifras', () {
      expect(MonthlyStat.keyOf(DateTime(2026, 3, 31, 23, 59)), '2026-03');
      expect(MonthlyStat.keyOf(DateTime(2026, 11)), '2026-11');
    });

    test('lee el doc, descarta IDs que no son un mes y acota los negativos', () {
      final stat = MonthlyStat.fromDoc('2026-03', {'count': 4, 'estimatedWeight': 1200});
      expect(stat!.count, 4);
      expect(stat.weightGrams, 1200.0);
      expect(stat.year, 2026);
      expect(stat.monthNumber, 3);

      expect(MonthlyStat.fromDoc('2026-13', {'count': 1}), isNull);
      expect(MonthlyStat.fromDoc('resumen', {'count': 1}), isNull);

      final negative = MonthlyStat.fromDoc('2026-04', {'count': -1, 'estimatedWeight': -50.5});
      expect(negative!.count, 0);
      expect(negative.weightGrams, 0.0);
    });

    test('agrega los eventos por mes en orden cronológico', () {
      final stats = MonthlyStat.fromEvents([
        buildEvent('u', DateTime(2026, 5, 2), 100),
        buildEvent('u', DateTime(2025, 12, 31), 200),
        buildEvent('u', DateTime(2026, 5, 20), 300),
      ]);
      expect(stats.map((s) => s.month), ['2025-12', '2026-05']);
      expect(stats.last.count, 2);
      expect(stats.last.weightGrams, 400.0);
    });
  });

  group('MonthlyEvolutionChart.slots', () {
    final stats = [
      const MonthlyStat(month: '2025-12', count: 2, weightGrams: 300),
      const MonthlyStat(month: '2026-03', count: 5, weightGrams: 900),
    ];

    test('con un año, de enero a diciembre y 0 en los meses sin datos', () {
      final months = MonthlyEvolutionChart.slots(stats, year: 2026, now: DateTime(2026, 6));
      expect(months.map((m) => m.month).first, '2026-01');
      expect(months.map((m) => m.month).last, '2026-12');
      expect(months.length, 12);
      expect(months[2].count, 5);
      expect(months.where((m) => m.count == 0).length, 11);
    });

    test('sin año, los últimos 12 meses aunque crucen de año', () {
      final months = MonthlyEvolutionChart.slots(stats, now: DateTime(2026, 2, 10));
      expect(months.first.month, '2025-03');
      expect(months.last.month, '2026-02');
      expect(months.firstWhere((m) => m.month == '2025-12').count, 2);
    });
  });

  test('en simulación salen de los eventos del usuario y siguen a los borrados', () async {
    final auth = AuthService();
    final db = DatabaseService();
    await auth.signIn(email: 'mensual@test.com', password: 'x');
    final uid = auth.currentUser!.uid;
    final now = DateTime.now();

    await db.addEvent(buildEvent(uid, now, 300));
    final second = await db.addEvent(buildEvent(uid, now, 300));

    var stats = await db.getMonthlyStats(uid);
    expect(stats.single.month, MonthlyStat.keyOf(now));
    expect(stats.single.count, 2);
    expect(stats.single.weightGrams, 600.0);

    await db.deleteEvent(second);
    stats = await db.getMonthlyStats(uid);
    expect(stats.single.count, 1);
  });

  group('gráfico', () {
    testWidgets('muestra el total del año y solo etiqueta el mes más alto', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: MonthlyEvolutionChart(
            year: 2026,
            stats: [
              MonthlyStat(month: '2026-01', count: 2, weightGrams: 300),
              MonthlyStat(month: '2026-03', count: 3, weightGrams: 500),
            ],
          ),
        ),
      ));

      expect(find.text('Total 2026: 5 KK · 0.8 kg'), findsOneWidget);
      expect(find.text('3'), findsOneWidget); // etiqueta del pico
      expect(find.text('2'), findsNothing); // el resto va en el tooltip

      // Tocar la columna de marzo muestra su detalle
      await tester.tap(find.byType(Tooltip).at(2));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('marzo 2026: 3 KK · 0.5 kg'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    });

    testWidgets('con el texto al 200 % la etiqueta del pico no desborda', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: MonthlyEvolutionChart(
              year: 2026,
              stats: [MonthlyStat(month: '2026-03', count: 3, weightGrams: 500)],
            ),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('sin registros en el periodo no pinta barras', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: MonthlyEvolutionChart(year: 2020, stats: [])),
      ));
      expect(find.text('Sin registros en este periodo.'), findsOneWidget);
      expect(find.byType(Tooltip), findsNothing);
    });

    testWidgets('el panel de estadísticas incluye la evolución mensual', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: StatsPanelScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Evolución Mensual 📅'), findsOneWidget);
      expect(find.byType(MonthlyEvolutionChart), findsOneWidget);
    });
  });
}
