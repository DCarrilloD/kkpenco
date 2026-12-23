import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kkpenco/repositories/profile_repository.dart';
import 'package:kkpenco/screens/login_screen.dart';
import 'package:kkpenco/screens/terms_gate.dart';
import 'package:kkpenco/services/auth_service.dart';
import 'package:kkpenco/utils/legal_texts.dart';

/// Requisito de Google Play: aceptar los términos antes de publicar nada, y
/// poder leer la política de privacidad dentro de la app.
void main() {
  const uid = 'ana_uid';
  const app = MaterialApp(home: TermsGate(uid: uid, child: Text('dentro')));
  final aceptar = find.widgetWithText(ElevatedButton, 'Aceptar y continuar');

  setUp(() async {
    useMockData = true;
    SharedPreferences.setMockInitialValues({});
    await AuthService().signIn(email: 'ana@kkpenco.com', password: '123456');
  });

  Future<void> abrir(WidgetTester tester, Widget pantalla) async {
    await tester.pumpWidget(pantalla);
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('no se entra hasta marcar las dos casillas y aceptar', (tester) async {
    await abrir(tester, app);
    expect(find.text('dentro'), findsNothing);
    expect(tester.widget<ElevatedButton>(aceptar).enabled, isFalse);

    await tocar(tester, find.byType(CheckboxListTile).first);
    expect(tester.widget<ElevatedButton>(aceptar).enabled, isFalse);

    await tocar(tester, find.byType(CheckboxListTile).last);
    await tocar(tester, aceptar);
    expect(find.text('dentro'), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('terms_version_$uid'), termsVersion);
  });

  testWidgets('con los términos aceptados se entra directamente', (tester) async {
    SharedPreferences.setMockInitialValues({'terms_version_$uid': termsVersion});
    await abrir(tester, app);
    expect(find.text('dentro'), findsOneWidget);
  });

  testWidgets('una versión anterior de los términos obliga a aceptar de nuevo', (tester) async {
    SharedPreferences.setMockInitialValues({'terms_version_$uid': termsVersion - 1});
    await abrir(tester, app);
    expect(find.text('dentro'), findsNothing);
  });

  testWidgets('no aceptar cierra la sesión', (tester) async {
    await abrir(tester, app);
    await tocar(tester, find.text('No acepto, cerrar sesión'));
    expect(AuthService().currentUser, isNull);
  });

  testWidgets('los textos legales se leen también antes de entrar', (tester) async {
    await abrir(tester, const MaterialApp(home: LoginScreen()));
    for (final documento in [termsOfUse, privacyPolicy]) {
      await tocar(tester, find.text(documento.title));
      expect(find.text(documento.sections.first.title), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });
}
