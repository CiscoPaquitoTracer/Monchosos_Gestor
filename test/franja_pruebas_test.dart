import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:monchosos_gestor/remoto/config.dart';
import 'package:monchosos_gestor/ui/comun/franja_pruebas.dart';

void main() {
  test('sin ENTORNO la app es la de producción', () {
    expect(Config.esPruebas, isFalse);
  });

  testWidgets('la franja se ve arriba y no tapa la pantalla', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => FranjaPruebas(child: child!),
        home: Scaffold(appBar: AppBar(title: const Text('Pedidos'))),
      ),
    );
    final franja = tester.getRect(find.textContaining('PRUEBAS'));
    expect(franja.top, lessThan(10));
    expect(
      tester.getRect(find.byType(AppBar)).top,
      greaterThanOrEqualTo(franja.bottom),
    );
  });
}
