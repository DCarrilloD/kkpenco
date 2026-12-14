import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kkpenco/models/event.dart';
import 'package:kkpenco/screens/tracker_screen.dart';
import 'package:kkpenco/services/auth_service.dart';
import 'package:kkpenco/services/database_service.dart';

/// CAL-2 del plan de desarrollo: el flujo principal de la app (registrar una
/// KK desde el tracker) probado de punta a punta en modo simulación.
void main() {
  setUp(() async {
    useMockData = true;
    SharedPreferences.setMockInitialValues({});
    await AuthService().signIn(email: 'ana@kkpenco.com', password: '123456');
  });

  testWidgets('registrar una KK muestra la confirmación', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: TrackerScreen()));
    await tester.pumpAndSettle();

    final boton = find.text('Registrar KK 💩');
    expect(boton, findsOneWidget);
    // El CustomScrollView (REN-1) recoloca los slivers en el siguiente frame
    await tester.ensureVisible(boton);
    await tester.pump();
    await tester.tap(boton);
    await tester.pumpAndSettle();

    expect(find.text('💩 Registro guardado con éxito'), findsOneWidget);
  });

  testWidgets('el color y la dificultad elegidos se guardan (BUG-8)', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: TrackerScreen()));
    await tester.pumpAndSettle();

    for (final etiqueta in ['Color Verde', 'Dificultad 5']) {
      final opcion = find.bySemanticsLabel(etiqueta);
      await tester.ensureVisible(opcion);
      await tester.pump();
      await tester.tap(opcion);
      await tester.pumpAndSettle();
    }
    expect(find.text('Dificultad · 5  (+5 K\$)'), findsOneWidget);

    final boton = find.text('Registrar KK 💩');
    await tester.ensureVisible(boton);
    await tester.pump();
    await tester.tap(boton);
    await tester.pumpAndSettle();

    final uid = AuthService().currentUser!.uid;
    final eventos = await DatabaseService().getUserEvents(uid);
    final ultimo = eventos.reduce((a, b) => a.timestamp.isAfter(b.timestamp) ? a : b);
    expect(ultimo.color, PoopColor.verde);
    expect(ultimo.difficulty, 5);
    expect(ultimo.kcoinsReward, greaterThanOrEqualTo(20)); // 15 + 5 por dificultad
  });

  testWidgets('el historial solo construye las tarjetas visibles (REN-1)', (tester) async {
    final uid = AuthService().currentUser!.uid;
    await tester.runAsync(() async {
      for (var i = 0; i < 15; i++) {
        await DatabaseService().addEvent(KKEvent(
          id: '',
          userId: uid,
          displayName: 'Ana',
          timestamp: DateTime.now().subtract(Duration(days: i + 1)),
          duration: 120,
          consistency: Consistency.normal,
          color: PoopColor.cafe,
          location: LocationTag.casa,
          difficulty: 3,
          estimatedWeight: 100,
        ));
      }
    });

    await tester.pumpWidget(const MaterialApp(home: TrackerScreen()));
    await tester.pumpAndSettle();

    final cabecera = find.text('Tu Historial Reciente');
    await tester.ensureVisible(cabecera);
    await tester.pump();
    await tester.tap(cabecera);
    await tester.pumpAndSettle();

    // Hay al menos 15 KKs cargadas (la primera página entera).
    // Bajar un poco para que asomen las primeras tarjetas
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Compartir en Chat'), findsWidgets);

    // Montadas = visibles + margen de caché; nunca las 15 de golpe
    final montadas = find.byTooltip('Compartir en Chat', skipOffstage: false);
    expect(montadas.evaluate().length, lessThan(15));
  });
}
