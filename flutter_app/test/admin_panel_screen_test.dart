import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kkpenco/screens/admin_panel_screen.dart';
import 'package:kkpenco/services/auth_service.dart';

/// Google Play exige poder borrar la cuenta de quien lo pide sin tener la app:
/// lo hace el admin desde su panel, con el correo de la cuenta.
void main() {
  testWidgets('borrar una cuenta pide el correo entero y avisa del resultado', (tester) async {
    // Más ancha que un móvil: la fuente de los tests ocupa más que la real
    tester.view.physicalSize = const Size(600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    useMockData = true;
    SharedPreferences.setMockInitialValues({});
    await AuthService().signIn(email: 'admin@kkpenco.com', password: '123456');

    await tester.pumpWidget(const MaterialApp(home: AdminPanelScreen()));
    await tester.pumpAndSettle();

    final borrar = find.widgetWithText(ElevatedButton, 'Borrar cuenta');
    Future<void> pedirBorrado(String email) async {
      await tester.tap(find.byTooltip('Borrar la cuenta de un usuario'));
      await tester.pumpAndSettle();
      expect(tester.widget<ElevatedButton>(borrar).enabled, isFalse);
      await tester.enterText(
        find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)),
        email,
      );
      await tester.pump();
    }

    // A medias no deja confirmar
    await pedirBorrado('amigo@');
    expect(tester.widget<ElevatedButton>(borrar).enabled, isFalse);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    await pedirBorrado('nadie@kkpenco.com');
    await tester.tap(borrar);
    await tester.pumpAndSettle();
    expect(find.text('No hay ninguna cuenta con ese correo.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await pedirBorrado('Amigo@kkpenco.com');
    await tester.tap(borrar);
    await tester.pumpAndSettle();
    expect(find.text('Cuenta de amigo@kkpenco.com borrada.'), findsOneWidget);
    expect(find.text('amigo@kkpenco.com'), findsNothing);
  });
}
