import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../datos/formato.dart';
import '../../datos/gastos/gasto.dart';
import '../../datos/pedidos/pedido.dart';
import '../../estado/proveedores.dart';
import '../comun/componentes.dart';
import '../comun/confirmar.dart';
import '../tema.dart';

/// Lo cobrado en el mes, lo que se gastó y lo que queda; aquí se registran los gastos del
/// día a día.
class PantallaGastos extends ConsumerStatefulWidget {
  const PantallaGastos({super.key});

  @override
  ConsumerState<PantallaGastos> createState() => _PantallaGastosState();
}

class _PantallaGastosState extends ConsumerState<PantallaGastos> {
  DateTime _mes = DateTime(DateTime.now().year, DateTime.now().month);

  Future<void> _abrir([Gasto? g]) => showDialog<void>(
    context: context,
    builder: (_) => _DialogoGasto(mes: (_mes.year, _mes.month), gasto: g),
  );

  @override
  Widget build(BuildContext context) {
    final proveedor = gastosProvider((_mes.year, _mes.month));
    final datos = ref.watch(proveedor);
    final balance = datos.valor;
    return Scaffold(
      // Solo se registran gastos del mes en curso (con la fecha y hora de ahora).
      floatingActionButton: esMesActual(_mes) && balance != null
          ? FloatingActionButton.extended(
              heroTag: 'registrar-gasto',
              onPressed: _abrir,
              icon: const Icon(Icons.add),
              label: const Text('Registrar gasto'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () => ref.read(proveedor.notifier).refrescar(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            Centrado(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SelectorMes(
                    mes: _mes,
                    onCambiar: (m) => setState(() => _mes = m),
                  ),
                  const SizedBox(height: 8),
                  if (balance != null)
                    _Contenido(balance: balance, onAbrir: _abrir)
                  else if (datos.error != null)
                    Mensaje(datos.error!, icono: Icons.error_outline)
                  else
                    const Cargando(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Contenido extends StatelessWidget {
  const _Contenido({required this.balance, required this.onAbrir});

  final BalanceGastos balance;
  final ValueChanged<Gasto> onAbrir;

  @override
  Widget build(BuildContext context) {
    final b = balance;
    Color? rojo(int monto) => monto < 0 ? context.alerta : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelDestacado(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Queda de lo cobrado'),
              Text(
                formatearCentavos(b.disponible),
                style: context.textos.displaySmall?.copyWith(
                  color: Colores.blanco,
                ),
              ),
              Text(
                'Cobrado ${formatearCentavos(b.totalCobrado)} − gastos ${formatearCentavos(b.totalGastos)}',
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Panel(
          child: Column(
            children: [
              FilaMonto(
                'Efectivo cobrado',
                formatearCentavos(b.cobradoEfectivo),
              ),
              FilaMonto(
                'Transferencia y tarjeta',
                formatearCentavos(b.totalCobrado - b.cobradoEfectivo),
              ),
              FilaMonto('Gastos', formatearCentavos(-b.totalGastos)),
              const Divider(height: 16),
              FilaMonto(
                'Queda en caja',
                formatearCentavos(b.enCaja),
                fuerte: true,
                color: rojo(b.enCaja),
              ),
              FilaMonto(
                'Queda en la cuenta',
                formatearCentavos(b.enCuenta),
                fuerte: true,
                color: rojo(b.enCuenta),
              ),
            ],
          ),
        ),
        if (b.gastos.isEmpty)
          const Mensaje(
            'No hay gastos registrados en este mes.\n'
            'Registra aquí el gas, la gasolina, el garrafón…',
            icono: Icons.payments_outlined,
          )
        else ...[
          const EncabezadoSeccion('En qué se fue'),
          Panel(
            child: Column(
              children: [
                for (final (c, total) in b.porCategoria)
                  FilaMonto(c.etiqueta, formatearCentavos(total)),
              ],
            ),
          ),
        ],
        for (final MapEntry(key: dia, value: gastos) in b.porDia.entries) ...[
          EncabezadoSeccion(
            '${formatearFechaLarga(dia)} · '
            '${formatearCentavos(gastos.fold(0, (s, g) => s + g.monto))}',
          ),
          for (final g in gastos)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _FilaGasto(gasto: g, onTap: () => onAbrir(g)),
            ),
        ],
      ],
    );
  }
}

class _FilaGasto extends StatelessWidget {
  const _FilaGasto({required this.gasto, required this.onTap});

  final Gasto gasto;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Panel(
    onTap: onTap,
    padding: const EdgeInsets.all(12),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(gasto.categoria.etiqueta, style: context.textos.titleSmall),
              Text(
                [
                  formatearHora(gasto.fecha),
                  gasto.metodo.etiqueta,
                  if (gasto.descripcion.isNotEmpty) gasto.descripcion,
                ].join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.textos.bodySmall?.copyWith(
                  color: context.colores.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Text(formatearCentavos(gasto.monto), style: context.textos.titleMedium),
      ],
    ),
  );
}

/// Registrar o corregir un gasto. Muestra cuánto queda de lo cobrado en el mes con ese método
/// de pago y avisa (sin impedirlo) si el gasto es mayor: pudo salir de la bolsa de alguien.
class _DialogoGasto extends ConsumerStatefulWidget {
  const _DialogoGasto({required this.mes, this.gasto});

  final (int, int) mes;
  final Gasto? gasto;

  @override
  ConsumerState<_DialogoGasto> createState() => _DialogoGastoState();
}

class _DialogoGastoState extends ConsumerState<_DialogoGasto> {
  late final _monto = TextEditingController(
    text: widget.gasto == null
        ? ''
        : formatearCentavos(widget.gasto!.monto).substring(1),
  );
  late final _descripcion = TextEditingController(
    text: widget.gasto?.descripcion,
  );
  late CategoriaGasto? _categoria = widget.gasto?.categoria;
  late MetodoPago _metodo = widget.gasto?.metodo ?? MetodoPago.efectivo;
  bool _guardando = false;

  @override
  void dispose() {
    _monto.dispose();
    _descripcion.dispose();
    super.dispose();
  }

  /// Aplica el cambio, actualiza Gastos y Resumen, y cierra. Si falla, el formulario sigue
  /// abierto con lo escrito.
  Future<void> _aplicar(Future<void> Function() cambio) async {
    final gastos = ref.read(gastosProvider(widget.mes).notifier);
    final contenedor = ProviderScope.containerOf(context, listen: false);
    setState(() => _guardando = true);
    final listo = await ref.ejecutar(() async {
      await cambio();
      contenedor.invalidate(resumenProvider);
      await gastos.refrescar();
    });
    if (!mounted) return;
    setState(() => _guardando = false);
    if (listo) Navigator.pop(context);
  }

  Future<void> _guardar(int monto) {
    final repo = ref.read(gastosRepoProvider);
    final gasto = Gasto(
      id: widget.gasto?.id ?? 0,
      fecha: widget.gasto?.fecha ?? DateTime.now(),
      categoria: _categoria!,
      descripcion: _descripcion.text,
      monto: monto,
      metodo: _metodo,
    );
    return _aplicar(() => repo.guardar(gasto));
  }

  Future<void> _eliminar(Gasto g) async {
    final ok = await confirmar(
      context,
      titulo: '¿Eliminar gasto?',
      mensaje:
          'Se quitará el gasto de ${formatearCentavos(g.monto)} (${g.categoria.etiqueta}). '
          'Quedará registrado en la bitácora quién lo eliminó.',
      confirmar: 'Eliminar',
      peligro: true,
    );
    if (!ok || !mounted) return;
    final repo = ref.read(gastosRepoProvider);
    await _aplicar(() => repo.eliminar(g));
  }

  @override
  Widget build(BuildContext context) {
    final anterior = widget.gasto;
    final monto = parsearPesos(_monto.text);
    final montoValido = monto != null && monto > 0;
    final otro = _categoria == CategoriaGasto.otro;
    final valido =
        montoValido &&
        _categoria != null &&
        (!otro || _descripcion.text.trim().isNotEmpty);
    final quedan = ref
        .watch(gastosProvider(widget.mes))
        .valor
        ?.disponiblePara(_metodo, anterior: anterior);
    final lugar = _metodo == MetodoPago.efectivo ? 'en caja' : 'en la cuenta';
    const margen = EdgeInsets.fromLTRB(0, 16, 0, 8);

    return AlertDialog(
      title: Text(anterior == null ? 'Registrar gasto' : 'Editar gasto'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (anterior != null) ...[
                Text(
                  formatearFechaHora(anterior.fecha),
                  style: context.textos.bodySmall,
                ),
                const SizedBox(height: 12),
              ],
              // Espacio para que la etiqueta flotante no se corte.
              const SizedBox(height: 6),
              TextField(
                controller: _monto,
                onChanged: (_) => setState(() {}),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Monto',
                  prefixText: r'$',
                  errorText: _monto.text.trim().isNotEmpty && !montoValido
                      ? 'Escribe un monto válido, ej. 150 o 89.50'
                      : null,
                ),
              ),
              const EncabezadoSeccion('¿En qué se gastó?', padding: margen),
              ChipsSeleccion<CategoriaGasto>(
                opciones: CategoriaGasto.values,
                elegido: _categoria,
                etiqueta: (c) => c.etiqueta,
                onElegir: (c) => setState(() => _categoria = c),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _descripcion,
                onChanged: (_) => setState(() {}),
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: otro
                      ? 'Detalle (obligatorio)'
                      : 'Detalle (opcional)',
                  hintText: 'Ej. garrafón, cloro, bolsas',
                ),
              ),
              const EncabezadoSeccion('¿Con qué se pagó?', padding: margen),
              ChipsSeleccion<MetodoPago>(
                opciones: MetodoPago.values,
                elegido: _metodo,
                etiqueta: (m) => m.etiqueta,
                onElegir: (m) => setState(() => _metodo = m),
              ),
              if (quedan != null) ...[
                const SizedBox(height: 12),
                Text(
                  'Quedan ${formatearCentavos(quedan)} $lugar de lo cobrado este mes.',
                  style: context.textos.bodySmall,
                ),
                if (montoValido && monto > quedan)
                  Text(
                    'Este gasto es mayor a lo que queda $lugar. Se registrará de todos modos.',
                    style: context.textos.bodySmall?.copyWith(
                      color: context.alerta,
                    ),
                  ),
              ],
              if (anterior != null) ...[
                const SizedBox(height: 16),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: context.alerta),
                  onPressed: _guardando ? null : () => _eliminar(anterior),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Eliminar gasto'),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: valido && !_guardando ? () => _guardar(monto) : null,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
