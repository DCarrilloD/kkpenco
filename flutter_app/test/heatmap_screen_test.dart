import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kkpenco/screens/heatmap_screen.dart';
import 'package:kkpenco/services/auth_service.dart';

/// Las dos pestañas del mapa piden las teselas a CARTO con la API key y
/// muestran el crédito obligatorio.
void main() {
  setUp(() async {
    useMockData = true;
    SharedPreferences.setMockInitialValues({});
    await AuthService().signIn(email: 'ana@kkpenco.com', password: '123456');
  });

  testWidgets('las dos pestañas llevan la key y el crédito del mapa', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: HeatmapScreen()));
    await tester.pump(const Duration(seconds: 1));

    void compruebaMapa() {
      final capa = tester.widget<TileLayer>(find.byType(TileLayer));
      expect(
        capa.urlTemplate,
        endsWith('.png?key=${const String.fromEnvironment('CARTO_API_KEY')}'),
      );
      expect(
        find.text('© OpenStreetMap contributors, © CARTO', findRichText: true),
        findsOneWidget,
      );
    }

    compruebaMapa();

    await tester.tap(find.text('Cacas por el Mundo'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    compruebaMapa();
  });
}
