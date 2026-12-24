import 'package:flutter_test/flutter_test.dart';
import 'package:monchosos_gestor/datos/gastos/gasto.dart';
import 'package:monchosos_gestor/datos/pedidos/pedido.dart';

Gasto gasto(
  int monto, {
  CategoriaGasto categoria = CategoriaGasto.gas,
  MetodoPago metodo = MetodoPago.efectivo,
  DateTime? fecha,
}) => Gasto(
  fecha: fecha ?? DateTime(2026, 12, 10, 12),
  categoria: categoria,
  monto: monto,
  metodo: metodo,
);

void main() {
  const cobrado = {
    MetodoPago.efectivo: 100000,
    MetodoPago.transferencia: 30000,
    MetodoPago.tarjeta: 20000,
  };

  test('lo que queda por caja y cuenta', () {
    final b = BalanceGastos(
      cobrado: cobrado,
      gastos: [
        gasto(5050, categoria: CategoriaGasto.limpieza),
        gasto(45000),
        gasto(
          12000,
          categoria: CategoriaGasto.servicios,
          metodo: MetodoPago.transferencia,
        ),
      ],
    );
    expect(b.totalCobrado, 150000);
    expect(b.totalGastos, 62050);
    expect(b.disponible, 87950);
    expect(b.enCaja, 49950); // 1000 − 450 − 50.50
    expect(b.enCuenta, 38000); // 300 + 200 − 120
    expect(b.disponiblePara(MetodoPago.efectivo), 49950);
    expect(b.disponiblePara(MetodoPago.tarjeta), 38000);
    expect(b.porCategoria.first, (CategoriaGasto.gas, 45000));
  });

  test('gastar más de lo cobrado queda negativo', () {
    final b = BalanceGastos(
      cobrado: const {MetodoPago.efectivo: 10000},
      gastos: [gasto(250000, categoria: CategoriaGasto.renta)],
    );
    expect(b.enCaja, -240000);
    expect(b.disponible, -240000);
    expect(b.enCuenta, 0);
  });

  test('al corregir, el gasto anterior vuelve a contar como disponible', () {
    final g = gasto(12000, metodo: MetodoPago.transferencia);
    final b = BalanceGastos(cobrado: cobrado, gastos: [g]);
    expect(b.disponiblePara(MetodoPago.transferencia, anterior: g), 50000);
    // La tarjeta sale de la misma cuenta que la transferencia.
    expect(b.disponiblePara(MetodoPago.tarjeta, anterior: g), 50000);
    expect(b.disponiblePara(MetodoPago.efectivo, anterior: g), 100000);
  });

  test('agrupa por día', () {
    final b = BalanceGastos(
      cobrado: const {},
      gastos: [
        gasto(1, fecha: DateTime(2026, 12, 11, 9)),
        gasto(2, fecha: DateTime(2026, 12, 10, 23)),
        gasto(3, fecha: DateTime(2026, 12, 10, 1)),
      ],
    );
    expect(b.porDia.keys, [DateTime(2026, 12, 11), DateTime(2026, 12, 10)]);
    expect(b.porDia.values.last.length, 2);
  });

  test('categorías iguales a la base de datos', () {
    // Debe coincidir con el CHECK de la tabla gastos (migración 001).
    expect(
      [for (final c in CategoriaGasto.values) c.db],
      [
        'gas',
        'gasolina',
        'transporte',
        'sueldos',
        'renta',
        'servicios',
        'mantenimiento',
        'limpieza',
        'equipo',
        'publicidad',
        'otro',
      ],
    );
    expect(CategoriaGasto.desdeDb('desconocida'), CategoriaGasto.otro);
  });
}
