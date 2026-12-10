import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kkpenco/screens/tracker_screen.dart';
import 'package:kkpenco/services/auth_service.dart';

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
}
