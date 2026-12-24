import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:monchosos_gestor/datos/formato.dart';
import 'package:monchosos_gestor/estado/proveedores.dart';
import 'package:monchosos_gestor/ui/gastos/gastos.dart';
import 'package:monchosos_gestor/ui/tema.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late List<http.Request> pedidas;
  late List<Map<String, dynamic>> filas;
  late SupabaseClient db;

  // Fuera de testWidgets: con su reloj simulado, cerrar el cliente nunca termina.
  setUp(() async {
    await initializeDateFormatting(localeMx);
    pedidas = [];
    filas = [];
    // Supabase de mentira: guarda los gastos en memoria.
    db = SupabaseClient(
      'http://prueba.local',
      'llave',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((r) async {
        pedidas.add(r);
        Object? cuerpo;
        if (r.url.path.endsWith('/rpc/resumen_mes')) {
          cuerpo = {
            'cobrado': {'efectivo': 1000, 'transferencia': 200, 'tarjeta': 0},
          };
        } else if (r.method == 'POST') {
          filas.add({'id': 7, ...jsonDecode(r.body) as Map<String, dynamic>});
        } else if (r.method == 'PATCH') {
          filas.single.addAll(jsonDecode(r.body) as Map<String, dynamic>);
        } else if (r.method == 'DELETE') {
          filas.clear();
        } else {
          cuerpo = filas;
        }
        return http.Response(
          cuerpo == null ? '' : jsonEncode(cuerpo),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
          request: r,
        );
      }),
    );
  });
  tearDown(() => db.dispose());

  testWidgets('muestra el balance, registra, corrige y elimina un gasto', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [supabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: temaMonchosos(Brightness.dark),
          home: const PantallaGastos(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(r'$1,200'), findsOneWidget);

    // Las dos condiciones sobre fecha llegan a la consulta (inicio y fin del mes).
    final consulta = pedidas.firstWhere((r) => r.url.path.endsWith('/gastos'));
    final hoy = DateTime.now();
    String utc(DateTime d) => d.toUtc().toIso8601String();
    expect(consulta.url.queryParametersAll['fecha'], [
      'gte.${utc(DateTime(hoy.year, hoy.month))}',
      'lt.${utc(DateTime(hoy.year, hoy.month + 1))}',
    ]);

    Finder boton(String t) => find.widgetWithText(FilledButton, t);
    bool activo(String t) =>
        tester.widget<FilledButton>(boton(t)).onPressed != null;

    // "Otro" exige el detalle.
    await tester.tap(find.text('Registrar gasto'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '1500.50');
    await tester.ensureVisible(find.text('Otro'));
    await tester.tap(find.text('Otro'));
    await tester.pump();
    expect(activo('Guardar'), isFalse);
    expect(find.textContaining('mayor a lo que queda en caja'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Garrafón');
    await tester.pump();
    await tester.tap(boton('Guardar'));
    await tester.pumpAndSettle();
    expect(filas.single['monto'], 1500.5);
    expect(filas.single['categoria'], 'otro');
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.textContaining('Garrafón'), findsOneWidget);
    expect(find.text(r'-$500.50'), findsOneWidget); // queda en caja

    // Corregir: el monto con miles se vuelve a leer bien.
    await tester.ensureVisible(find.textContaining('Garrafón'));
    await tester.tap(find.textContaining('Garrafón'));
    await tester.pumpAndSettle();
    expect(find.text('1,500.50'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '100');
    await tester.pump();
    await tester.tap(boton('Guardar'));
    await tester.pumpAndSettle();
    expect(filas.single['monto'], 100);

    // Eliminar pide confirmación.
    await tester.ensureVisible(find.textContaining('Garrafón'));
    await tester.tap(find.textContaining('Garrafón'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Eliminar gasto'));
    await tester.tap(find.text('Eliminar gasto'));
    await tester.pumpAndSettle();
    expect(filas, isNotEmpty);
    await tester.tap(boton('Eliminar'));
    await tester.pumpAndSettle();
    expect(filas, isEmpty);
    expect(find.textContaining('No hay gastos registrados'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}
