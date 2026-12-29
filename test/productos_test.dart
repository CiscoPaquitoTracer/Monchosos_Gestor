import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:monchosos_gestor/datos/errores.dart';
import 'package:monchosos_gestor/datos/formato.dart';
import 'package:monchosos_gestor/datos/inventario/insumo.dart';
import 'package:monchosos_gestor/datos/menu/armar_renglon.dart';
import 'package:monchosos_gestor/datos/menu/menu.dart';
import 'package:monchosos_gestor/datos/menu/receta.dart';
import 'package:monchosos_gestor/estado/proveedores.dart';
import 'package:monchosos_gestor/ui/inventario/inventario.dart';
import 'package:monchosos_gestor/ui/menu/menu_precios.dart';
import 'package:monchosos_gestor/ui/tema.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> _insumo(int id, String nombre, String unidad, num hay) => {
  'id': id,
  'nombre': nombre,
  'categoria': unidad == 'kg' ? 'carnes' : 'aderezos',
  'unidad': unidad,
  'cantidad': hay,
  'stock_minimo': 0,
  'costo_unitario': 0,
};

void main() {
  tearDown(() => Menu.actualizar(const []));

  group('Productos creados en la app', () {
    test('aparecen en su categoría y se pueden vender', () {
      Menu.actualizar(const [
        PrecioDb(
          id: 90,
          categoriaDb: 'Burgers',
          nombre: 'La Nueva',
          precio: 11000,
          activo: true,
          descripcion: 'Doble queso',
          conReceta: {0},
        ),
        // Ni los combos ni lo que no está en la app ("Extras") se agregan.
        PrecioDb(
          id: 91,
          categoriaDb: 'Combos',
          nombre: 'Combo raro',
          precio: 100,
          activo: true,
        ),
        PrecioDb(
          id: 92,
          categoriaDb: 'Extras',
          nombre: 'Extra',
          precio: 100,
          activo: true,
        ),
      ]);
      expect(Menu.productos.length, 36);
      final nueva = Menu.deCategoria(CategoriaMenu.burgers).last;
      expect(nueva.nombre, 'La Nueva');
      expect(nueva.creadoEnApp, isTrue);
      expect(nueva.descuentaInsumos(null), isTrue);
      final r = armarRenglon(nueva, cantidad: 2);
      expect((r.categoriaDb, r.productoDb), ('Burgers', 'La Nueva'));
      expect(r.subtotal, 22000);
    });

    test('un nombre repetido en otra categoría se distingue', () {
      Menu.actualizar(const [
        PrecioDb(
          id: 90,
          categoriaDb: 'Doggos Jumbo',
          nombre: 'Glotona',
          precio: 5000,
          activo: true,
        ),
      ]);
      expect(
        Menu.nombreCompleto(Menu.producto('burger-glotona')),
        'Burger Glotona',
      );
      expect(Menu.nombreCompleto(Menu.producto('db-90')), 'Doggo Glotona');
    });
  });

  group('Receta', () {
    final carne = Insumo.desdeFila(_insumo(1, 'Carne', 'kg', 5));
    final catsup = Insumo.desdeFila(_insumo(2, 'Catsup', 'pieza', 50));

    test('se escribe en gramos, mililitros o piezas', () {
      expect(leerReceta('150', carne), 0.15);
      expect(leerReceta(' 2 ', catsup), 2);
      expect(textoReceta(0.15, Unidad.kilogramo), '150');
      expect(textoReceta(0.035, Unidad.litro), '35');
      for (final malo in ['', '0', '-1', '1.5', '1,500', 'x']) {
        expect(
          () => leerReceta(malo, carne),
          throwsA(isA<ErrorValidacion>()),
          reason: malo,
        );
      }
    });

    test('cantidad escrita a mano', () {
      expect(leerCantidad('2,5', Unidad.kilogramo), 2.5);
      expect(leerCantidad('40', Unidad.pieza), 40);
      expect(leerCantidad('0', Unidad.pieza), 0);
      for (final malo in ['', '-1', 'x', '1.5']) {
        expect(leerCantidad(malo, Unidad.pieza), isNull, reason: malo);
      }
    });
  });

  group('Pantallas', () {
    late SupabaseClient db;
    late List<(String, Map<String, dynamic>)> llamadas;
    late List<Map<String, dynamic>> productos;
    late List<Map<String, dynamic>> insumos;
    late List<Map<String, dynamic>> recetas;
    late bool fallaReceta;
    late bool conVentas;

    // Fuera de testWidgets: con su reloj simulado, cerrar el cliente nunca termina.
    setUp(() async {
      await initializeDateFormatting(localeMx);
      llamadas = [];
      insumos = [
        _insumo(1, 'Carne molida', 'kg', 5),
        _insumo(2, 'Catsup en sobres', 'pieza', 50),
      ];
      productos = [
        {
          'id': 10,
          'nombre': 'Junior',
          'precio': 75,
          'activo': true,
          'categorias_menu': {'nombre': 'Burgers'},
          'variantes': <Object>[],
          'recetas': [
            {'variante_id': null},
          ],
        },
      ];
      recetas = [
        {'variante_id': null, 'cantidad': 0.15, 'insumos': insumos[0]},
      ];
      fallaReceta = false;
      conVentas = false;
      db = SupabaseClient(
        'http://prueba.local',
        'llave',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((r) async {
          final ruta = r.url.pathSegments.last;
          Object? cuerpo;
          var estado = 200;
          if (r.method == 'POST') {
            final datos = jsonDecode(r.body) as Map<String, dynamic>;
            llamadas.add((ruta, datos));
            cuerpo = 1;
            if (ruta == 'guardar_producto' && datos['datos']['id'] == null) {
              productos.add({
                'id': 99,
                'nombre': datos['datos']['nombre'],
                'precio': datos['datos']['precio'],
                'activo': true,
                'categorias_menu': {'nombre': datos['datos']['categoria']},
                'variantes': <Object>[],
                'recetas': <Object>[],
              });
            }
          } else if (r.method == 'DELETE') {
            if (conVentas) {
              estado = 409;
              cuerpo = {'code': '23503', 'message': 'violates foreign key'};
            } else {
              productos.removeWhere((p) => p['id'] == 99);
            }
          } else if (ruta == 'recetas') {
            if (fallaReceta) {
              estado = 400;
              cuerpo = {'code': 'X', 'message': 'Falla de prueba'};
            } else {
              cuerpo = recetas;
            }
          } else {
            cuerpo = ruta == 'insumos' ? insumos : productos;
          }
          return http.Response(
            cuerpo == null ? '' : jsonEncode(cuerpo),
            estado,
            headers: {'content-type': 'application/json; charset=utf-8'},
            request: r,
          );
        }),
      );
    });
    tearDown(() => db.dispose());

    Future<void> abrir(WidgetTester tester, Widget pantalla) async {
      // Teléfono angosto: que nada se desborde.
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [supabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: temaMonchosos(Brightness.light),
            home: pantalla,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder boton(String t) => find.widgetWithText(FilledButton, t);
    Finder campo(String t) => find.widgetWithText(TextField, t);
    Future<void> tocar(WidgetTester tester, Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    testWidgets('crea un producto con sus insumos y lo elimina', (
      tester,
    ) async {
      await abrir(tester, const PantallaMenu());
      await tocar(tester, find.text('Agregar producto'));
      await tester.enterText(campo('Nombre'), 'La Nueva');
      await tester.enterText(campo('Precio'), '110');

      await tocar(tester, find.text('Agregar insumo'));
      await tester.enterText(campo('Buscar'), 'carne');
      await tester.pumpAndSettle();
      expect(find.text('Catsup en sobres'), findsNothing);
      await tocar(tester, find.text('Carne molida'));
      await tocar(tester, find.text('Agregar insumo'));
      expect(find.text('Carne molida'), findsOneWidget); // ya no se ofrece
      await tocar(tester, find.text('Catsup en sobres'));

      // Falta decir cuánta carne lleva.
      await tocar(tester, boton('Agregar'));
      expect(find.textContaining('Escribe cuánto se usa'), findsOneWidget);
      expect(llamadas, isEmpty);

      final cantidades = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.hintText == '0',
        ),
      );
      await tester.enterText(cantidades.at(0), '150');
      await tester.enterText(cantidades.at(1), '2');
      await tocar(tester, boton('Agregar'));
      expect(
        find.textContaining('150 g de Carne molida, 2 pz de Catsup en sobres'),
        findsOneWidget,
      );
      await tester.tap(boton('Agregar').last);
      await tester.pumpAndSettle();

      final (funcion, datos) = llamadas.single;
      expect(funcion, 'guardar_producto');
      expect(datos['datos'], {
        'categoria': 'Burgers',
        'nombre': 'La Nueva',
        'descripcion': '',
        'precio': 110,
        'activo': true,
        'receta': [
          {'insumo_id': 1, 'cantidad': 0.15},
          {'insumo_id': 2, 'cantidad': 2},
        ],
      });
      expect(find.byType(AlertDialog), findsNothing);

      // Con ventas no se puede eliminar y lo explica; sin ventas, sí.
      await tester.scrollUntilVisible(
        find.text('La Nueva'),
        200,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      conVentas = true;
      await tocar(tester, find.text('La Nueva'));
      await tocar(tester, find.text('Eliminar producto'));
      await tester.tap(boton('Eliminar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Ya tiene ventas'), findsOneWidget);
      conVentas = false;
      await tocar(tester, find.text('Eliminar producto'));
      await tester.tap(boton('Eliminar'));
      await tester.pumpAndSettle();
      expect(find.text('La Nueva'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('edita la receta de un producto del menú', (tester) async {
      await abrir(tester, const PantallaMenu());
      await tocar(tester, find.text('Burger Junior'));
      expect(campo('Nombre'), findsNothing); // se empata por nombre
      expect(find.text('Eliminar producto'), findsNothing);
      expect(find.text('150'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, '150'), '180');
      await tocar(tester, boton('Guardar'));
      await tester.tap(boton('Guardar').last);
      await tester.pumpAndSettle();
      expect(llamadas.single.$2['datos'], {
        'id': 10,
        'precio': 75,
        'activo': true,
        'receta': [
          {'insumo_id': 1, 'cantidad': 0.18},
        ],
      });
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('si la receta no carga, no deja guardar', (tester) async {
      fallaReceta = true;
      await abrir(tester, const PantallaMenu());
      await tocar(tester, find.text('Burger Junior'));
      expect(find.text('Falla de prueba'), findsOneWidget);
      expect(tester.widget<FilledButton>(boton('Guardar')).onPressed, isNull);
      fallaReceta = false;
      await tocar(tester, find.text('Reintentar').last);
      expect(find.text('150'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('inventario: escribir la cantidad, quitar y agregar', (
      tester,
    ) async {
      await abrir(tester, const PantallaInventario());
      // Tocar el número: se escribe cuánto hay.
      await tester.tap(find.text('50 pz'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '1.5');
      await tester.pump();
      expect(find.text('Escribe un número entero.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '32');
      await tester.pump();
      await tester.tap(boton('Guardar'));
      await tester.pumpAndSettle();
      expect(llamadas.last.$1, 'guardar_insumo');
      expect(llamadas.last.$2['datos']['cantidad'], 32);
      expect(llamadas.last.$2['datos']['nombre'], 'Catsup en sobres');

      // Menos: se escribe cuánto se quita, sin pasarse de lo que hay.
      await tester.tap(find.byTooltip('Menos').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '51');
      await tester.pump();
      expect(find.text('No hay tanto.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '18');
      await tester.pump();
      expect(find.text('Quedarán 32 pz'), findsOneWidget);
      await tester.tap(boton('Guardar'));
      await tester.pumpAndSettle();
      expect(llamadas.last.$2, {'p_insumo_id': 2, 'p_delta': -18});

      // Más: los botones siguen funcionando.
      await tester.tap(find.byTooltip('Más').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Más').last);
      await tester.pump();
      expect(find.text('Quedarán 6 kg'), findsOneWidget);
      await tester.tap(boton('Guardar'));
      await tester.pumpAndSettle();
      expect(llamadas.last.$2, {'p_insumo_id': 1, 'p_delta': 1});
      await tester.pumpWidget(const SizedBox());
    });
  });
}
