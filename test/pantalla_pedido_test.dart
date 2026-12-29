import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:monchosos_gestor/datos/formato.dart';
import 'package:monchosos_gestor/datos/menu/menu.dart';
import 'package:monchosos_gestor/estado/proveedores.dart';
import 'package:monchosos_gestor/ui/comun/franja_pruebas.dart';
import 'package:monchosos_gestor/ui/pedidos/detalle.dart';
import 'package:monchosos_gestor/ui/pedidos/editor.dart';
import 'package:monchosos_gestor/ui/tema.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late SupabaseClient db;
  late List<Map<String, dynamic>> guardados;

  // Fuera de testWidgets: con su reloj simulado, cerrar el cliente nunca termina.
  setUp(() async {
    await initializeDateFormatting(localeMx);
    guardados = [];
    db = SupabaseClient(
      'http://prueba.local',
      'llave',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((r) async {
        Object cuerpo = <Object>[];
        if (r.url.path.endsWith('/rpc/guardar_venta')) {
          guardados.add(
            (jsonDecode(r.body) as Map)['datos'] as Map<String, dynamic>,
          );
          cuerpo = 7;
        } else if (r.url.path.endsWith('/ventas')) {
          final fila = {
            'id': 7,
            'fecha': '2026-12-28T20:00:00Z',
            'tipo_entrega': 'local',
            'estado': 'abierta',
            'descuento': 0,
            'pagos': <Object>[],
            'venta_detalle': [
              {
                'id': 1,
                'cantidad': 2,
                'precio_unitario': 120,
                'productos': {
                  'nombre': 'Glotona',
                  'categorias_menu': {'nombre': 'Burgers'},
                },
                'venta_componentes': <Object>[],
              },
            ],
          };
          final unico = (r.headers['Accept'] ?? r.headers['accept'] ?? '')
              .contains('vnd.pgrst.object');
          cuerpo = unico ? fila : [fila];
        }
        return http.Response(
          jsonEncode(cuerpo),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
          request: r,
        );
      }),
    );
  });
  tearDown(() async {
    Menu.actualizar(const []);
    await db.dispose();
  });

  for (final (nombre, tamano) in const [
    ('teléfono', Size(360, 740)),
    ('iPad', Size(1180, 820)),
    ('computadora', Size(1850, 980)),
  ]) {
    testWidgets('tomar un pedido de principio a fin en $nombre', (
      tester,
    ) async {
      tester.view.physicalSize = tamano;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [supabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: temaMonchosos(Brightness.dark),
            builder: (_, child) => FranjaPruebas(child: child!),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const EditorPedido(),
                    ),
                  ),
                  child: const Text('Tomar pedido'),
                ),
              ),
            ),
          ),
        ),
      );
      Future<void> tocar(Finder f) async {
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tocar(find.text('Tomar pedido'));
      // La barra de abajo solo ocupa su alto: el menú y la flecha quedan a la vista.
      final barra = tester.getRect(find.text('Revisar pedido'));
      expect(barra.top, greaterThan(tamano.height - 80));
      expect(find.byType(BackButton).hitTestable(), findsOneWidget);

      // Regresar sin agregar nada.
      await tocar(find.byType(BackButton));
      expect(find.text('Tomar pedido'), findsOneWidget);
      await tocar(find.text('Tomar pedido'));

      await tocar(find.text('Glotona').hitTestable());
      await tocar(find.text('Glotona').hitTestable());
      expect(find.text(r'2 artículos · $240'), findsOneWidget);

      // De la revisión se regresa al menú, y de vuelta.
      await tocar(find.text('Revisar pedido'));
      expect(find.text('Guardar pedido').hitTestable(), findsOneWidget);
      await tocar(find.byType(BackButton));
      await tocar(find.text('Revisar pedido'));
      await tocar(find.text('Guardar pedido'));

      expect(guardados.single['renglones'], [
        {
          'categoria': 'Burgers',
          'producto': 'Glotona',
          'variante': null,
          'sabor': null,
          'cantidad': 2,
          'precio_unitario': 120,
          'notas': '',
          'componentes': <Object>[],
        },
      ]);
      expect(find.byType(DetallePedido), findsOneWidget);
      expect(find.textContaining('Glotona').hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
