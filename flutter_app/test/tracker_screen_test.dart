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
    await tester.ensureVisible(boton);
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
      await tester.tap(opcion);
      await tester.pumpAndSettle();
    }
    expect(find.text('Dificultad · 5  (+5 K\$)'), findsOneWidget);

    final boton = find.text('Registrar KK 💩');
    await tester.ensureVisible(boton);
    await tester.tap(boton);
    await tester.pumpAndSettle();

    final uid = AuthService().currentUser!.uid;
    final eventos = await DatabaseService().getUserEvents(uid);
    final ultimo = eventos.reduce((a, b) => a.timestamp.isAfter(b.timestamp) ? a : b);
    expect(ultimo.color, PoopColor.verde);
    expect(ultimo.difficulty, 5);
    expect(ultimo.kcoinsReward, greaterThanOrEqualTo(20)); // 15 + 5 por dificultad
  });
}
