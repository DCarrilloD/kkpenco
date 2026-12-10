import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kkpenco/screens/login_screen.dart';
import 'package:kkpenco/services/auth_service.dart';

/// CAL-2 del plan de desarrollo: tests de widget reales del login en modo
/// simulación (sustituyen al antiguo smoke test vacío).
void main() {
  setUp(() async {
    useMockData = true;
    SharedPreferences.setMockInitialValues({});
    await AuthService().signOut();
  });

  Future<void> abrirLogin(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.pumpAndSettle();
  }

  Finder campo(String etiqueta) => find.widgetWithText(TextFormField, etiqueta);
  final botonEntrar = find.widgetWithText(ElevatedButton, 'Iniciar Sesión');

  testWidgets('sin datos, el formulario muestra los errores de validación', (tester) async {
    await abrirLogin(tester);

    await tester.tap(botonEntrar);
    await tester.pump();

    expect(find.text('Ingresa tu correo'), findsOneWidget);
    expect(find.text('La contraseña debe tener al menos 6 caracteres'), findsOneWidget);
    expect(AuthService().currentUser, isNull);
  });

  testWidgets('un correo mal escrito se rechaza', (tester) async {
    await abrirLogin(tester);

    await tester.enterText(campo('Correo electrónico'), 'ana-sin-arroba');
    await tester.enterText(campo('Contraseña'), '123456');
    await tester.tap(botonEntrar);
    await tester.pump();

    expect(find.text('Correo no válido'), findsOneWidget);
    expect(AuthService().currentUser, isNull);
  });

  testWidgets('el enlace de registro muestra el campo de nombre', (tester) async {
    await abrirLogin(tester);
    expect(find.text('Nombre de usuario'), findsNothing);

    await tester.tap(find.text('¿No tienes cuenta? Regístrate aquí'));
    await tester.pumpAndSettle();

    expect(find.text('Nombre de usuario'), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, 'Crear Cuenta'), findsOneWidget);
  });

  testWidgets('un login válido en simulación abre la sesión', (tester) async {
    await abrirLogin(tester);

    await tester.enterText(campo('Correo electrónico'), 'ana@kkpenco.com');
    await tester.enterText(campo('Contraseña'), '123456');
    await tester.tap(botonEntrar);
    await tester.pumpAndSettle();

    expect(AuthService().currentUser?.email, 'ana@kkpenco.com');
    expect(find.textContaining('Error'), findsNothing);
  });
}
