import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kkpenco/main.dart';
import 'package:kkpenco/services/auth_service.dart';

/// REN-6 del plan de desarrollo: el cambio de pestaña se anima con
/// FadeTransition + ScaleTransition (sin reconstruir el árbol en cada frame)
/// y termina en la pestaña pedida, opaca y a escala 1.
void main() {
  setUp(() async {
    useMockData = true;
    SharedPreferences.setMockInitialValues({});
    await AuthService().signIn(email: 'ana@kkpenco.com', password: '123456');
  });

  testWidgets('cambiar de pestaña hace fundido y zoom en el sentido del cambio', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MainNavigationScreen()));
    await tester.pump();

    final fundidoFinder = find.byWidgetPredicate((w) => w is FadeTransition && w.child is ScaleTransition);
    double opacidad() => tester.widget<FadeTransition>(fundidoFinder).opacity.value;
    double escala() => (tester.widget<FadeTransition>(fundidoFinder).child! as ScaleTransition).scale.value;
    int pestana() => tester
        .widget<IndexedStack>(find.descendant(of: fundidoFinder, matching: find.byType(IndexedStack)).first)
        .index!;

    expect(opacidad(), 1.0);
    expect(pestana(), 0);

    // Hacia la derecha: entra acercándose (escala > 1)
    await tester.tap(find.text('Ranking').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(pestana(), 1);
    expect(opacidad(), inExclusiveRange(0.35, 1.0));
    expect(escala(), greaterThan(1.0));

    await tester.pump(const Duration(milliseconds: 400));
    expect(opacidad(), 1.0);
    expect(escala(), 1.0);

    // Hacia la izquierda: entra alejándose (escala < 1)
    await tester.tap(find.text('Tracker').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(pestana(), 0);
    expect(escala(), lessThan(1.0));

    await tester.pump(const Duration(milliseconds: 400));
    expect(opacidad(), 1.0);
    expect(escala(), 1.0);
  });
}
