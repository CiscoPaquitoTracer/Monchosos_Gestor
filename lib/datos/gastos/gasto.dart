import '../formato.dart';
import '../pedidos/pedido.dart';

/// Mismos valores que el CHECK de la tabla gastos en Supabase.
enum CategoriaGasto {
  gas('Gas', 'gas'),
  gasolina('Gasolina', 'gasolina'),
  transporte('Transporte', 'transporte'),
  sueldos('Sueldos', 'sueldos'),
  renta('Renta', 'renta'),
  servicios('Luz, agua, internet', 'servicios'),
  mantenimiento('Mantenimiento', 'mantenimiento'),
  limpieza('Limpieza', 'limpieza'),
  equipo('Equipo', 'equipo'),
  publicidad('Publicidad', 'publicidad'),
  otro('Otro', 'otro');

  const CategoriaGasto(this.etiqueta, this.db);

  final String etiqueta;
  final String db;

  static CategoriaGasto desdeDb(String? v) =>
      values.where((c) => c.db == v).firstOrNull ?? CategoriaGasto.otro;
}

/// Un gasto. [monto] en centavos; [id] = 0 mientras no se guarda.
class Gasto {
  const Gasto({
    this.id = 0,
    required this.fecha,
    required this.categoria,
    this.descripcion = '',
    required this.monto,
    this.metodo = MetodoPago.efectivo,
  });

  factory Gasto.desdeFila(Map<String, dynamic> f) => Gasto(
    id: (f['id'] as num).toInt(),
    fecha: DateTime.parse(f['fecha'] as String).toLocal(),
    categoria: CategoriaGasto.desdeDb(f['categoria'] as String?),
    descripcion: f['descripcion'] as String? ?? '',
    monto: aCentavos(numeroDe(f['monto'])),
    metodo: MetodoPago.desdeDb(f['metodo_pago'] as String?),
  );

  final int id;
  final DateTime fecha;
  final CategoriaGasto categoria;
  final String descripcion;
  final int monto;
  final MetodoPago metodo;

  /// Lo que se manda a Supabase. Quién lo registró lo pone la base de datos.
  Map<String, dynamic> aFila() => {
    'fecha': fecha.toUtc().toIso8601String(),
    'categoria': categoria.db,
    'descripcion': descripcion.trim().isEmpty ? null : descripcion.trim(),
    'monto': aPesos(monto),
    'metodo_pago': metodo.db,
  };
}

/// Lo cobrado en el mes contra lo gastado. "En caja" es el efectivo; "en la cuenta" junta
/// transferencias y tarjeta (todo llega a Mercado Pago). Importes en centavos.
class BalanceGastos {
  const BalanceGastos({required this.cobrado, required this.gastos});

  final Map<MetodoPago, int> cobrado;
  final List<Gasto> gastos;

  int get totalCobrado => cobrado.values.fold(0, (s, v) => s + v);
  int get totalGastos => gastos.fold(0, (s, g) => s + g.monto);
  int get cobradoEfectivo => cobrado[MetodoPago.efectivo] ?? 0;

  /// Lo que queda de lo cobrado (negativo = se gastó más de lo cobrado).
  int get disponible => totalCobrado - totalGastos;

  int get enCaja =>
      cobradoEfectivo -
      gastos
          .where((g) => g.metodo == MetodoPago.efectivo)
          .fold(0, (s, g) => s + g.monto);
  int get enCuenta => disponible - enCaja;

  /// Lo que queda para pagar con [metodo]: el efectivo sale de la caja, lo demás de la
  /// cuenta. Al corregir un gasto ([anterior]), lo que ya se había tomado de ese mismo lugar
  /// vuelve a contar.
  int disponiblePara(MetodoPago metodo, {Gasto? anterior}) {
    final efectivo = metodo == MetodoPago.efectivo;
    final mismoLugar =
        anterior != null &&
        (anterior.metodo == MetodoPago.efectivo) == efectivo;
    return (efectivo ? enCaja : enCuenta) + (mismoLugar ? anterior.monto : 0);
  }

  /// Categorías de mayor a menor gasto.
  List<(CategoriaGasto, int)> get porCategoria {
    final totales = <CategoriaGasto, int>{};
    for (final g in gastos) {
      totales[g.categoria] = (totales[g.categoria] ?? 0) + g.monto;
    }
    return [for (final e in totales.entries) (e.key, e.value)]
      ..sort((a, b) => b.$2.compareTo(a.$2));
  }

  /// Gastos agrupados por día, en el orden en que llegan (del más reciente al más viejo).
  Map<DateTime, List<Gasto>> get porDia {
    final dias = <DateTime, List<Gasto>>{};
    for (final g in gastos) {
      dias.putIfAbsent(inicioDelDia(g.fecha), () => []).add(g);
    }
    return dias;
  }
}
