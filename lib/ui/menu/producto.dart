import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../datos/errores.dart';
import '../../datos/formato.dart';
import '../../datos/inventario/insumo.dart';
import '../../datos/menu/menu.dart';
import '../../datos/menu/receta.dart';
import '../../estado/proveedores.dart';
import '../../remoto/mensaje_error.dart';
import '../comun/componentes.dart';
import '../comun/confirmar.dart';
import '../tema.dart';

/// Crear un producto ([producto] null) o cambiar su precio, disponibilidad e insumos.
/// Con [variante] se edita solo ese tamaño. Regresa true si algo cambió.
class DialogoProducto extends ConsumerStatefulWidget {
  const DialogoProducto({
    super.key,
    this.producto,
    this.variante,
    this.categoria = CategoriaMenu.burgers,
  });

  final ProductoMenu? producto;
  final Variante? variante;

  /// Categoría sugerida para un producto nuevo.
  final CategoriaMenu categoria;

  /// Los combos llevan grupos a elegir: no se crean desde la app.
  static List<CategoriaMenu> get categorias => [
    for (final c in CategoriaMenu.values)
      if (c != CategoriaMenu.combos) c,
  ];

  @override
  ConsumerState<DialogoProducto> createState() => _DialogoProductoState();
}

/// Un insumo de la receta mientras se escribe.
class _Linea {
  _Linea(this.insumo, String texto)
    : texto = TextEditingController(text: texto);

  final Insumo insumo;
  final TextEditingController texto;
}

class _DialogoProductoState extends ConsumerState<DialogoProducto> {
  late final _nombre = TextEditingController(text: _p?.nombre ?? '');
  late final _descripcion = TextEditingController(text: _p?.descripcion ?? '');
  late final _precio = TextEditingController(
    text: _p == null
        ? ''
        : formatearCentavos(_v?.precio ?? _p!.precio ?? 0)
              .replaceFirst(r'$', '')
              .replaceAll(',', ''),
  );
  late CategoriaMenu _categoria =
      DialogoProducto.categorias.contains(widget.categoria)
      ? widget.categoria
      : CategoriaMenu.burgers;
  late bool _activo = _v?.activo ?? _p?.activo ?? true;

  /// null = todavía no carga. No se guarda sin cargarla: se borraría la que ya había.
  List<_Linea>? _receta;
  List<Insumo> _insumos = const [];
  String? _errorCarga;
  String? _error;
  bool _guardando = false;

  ProductoMenu? get _p => widget.producto;
  Variante? get _v => widget.variante;
  bool get _nuevo => _p == null;

  /// Los productos que vienen en el código se empatan por nombre: ese no se cambia.
  bool get _editaNombre => _nuevo || _p!.creadoEnApp;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    for (final c in [_nombre, _descripcion, _precio]) {
      c.dispose();
    }
    for (final l in _receta ?? const <_Linea>[]) {
      l.texto.dispose();
    }
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() => _errorCarga = null);
    try {
      final pideInsumos = ref.read(inventarioRepoProvider).consultar();
      final pideReceta = _nuevo
          ? Future.value(const <Ingrediente>[])
          : ref.read(menuRepoProvider).receta(_p!, _v);
      await Future.wait([pideInsumos, pideReceta]);
      final insumos = await pideInsumos;
      final receta = await pideReceta;
      if (!mounted) return;
      setState(() {
        _insumos = insumos;
        _receta = [
          for (final i in receta)
            _Linea(i.insumo, textoReceta(i.cantidad, i.insumo.unidad)),
        ];
      });
    } catch (e) {
      if (mounted) setState(() => _errorCarga = mensajeDeError(e));
    }
  }

  Future<void> _agregarInsumo() async {
    final usados = {for (final l in _receta!) l.insumo.id};
    final elegido = await showDialog<Insumo>(
      context: context,
      builder: (_) => _ElegirInsumo([
        for (final i in _insumos)
          if (!usados.contains(i.id)) i,
      ]),
    );
    if (elegido == null || !mounted) return;
    setState(
      () => _receta!.add(
        _Linea(elegido, elegido.unidad == Unidad.pieza ? '1' : ''),
      ),
    );
  }

  Future<void> _guardar() async {
    final nombre = _nombre.text.trim();
    final int precio;
    final List<Ingrediente> receta;
    try {
      if (_editaNombre && nombre.isEmpty) {
        throw const ErrorValidacion('Escribe el nombre del producto.');
      }
      final c = parsearPesos(_precio.text);
      if (c == null || c <= 0) {
        throw const ErrorValidacion('Escribe un precio mayor a \$0.');
      }
      precio = c;
      receta = [
        for (final l in _receta!)
          Ingrediente(l.insumo, leerReceta(l.texto.text, l.insumo)),
      ];
    } on ErrorValidacion catch (e) {
      setState(() => _error = e.mensaje);
      return;
    }
    setState(() => _error = null);
    final ok = await confirmar(
      context,
      titulo: _nuevo ? '¿Agregar $nombre?' : '¿Guardar cambios?',
      mensaje: [
        '${formatearCentavos(precio)}${_activo ? '' : ' · No disponible'}',
        receta.isEmpty
            ? 'Sin insumos: al venderlo no se descuenta nada del inventario.'
            : 'Cada venta descuenta: ${describirReceta(receta)}.',
      ].join('\n'),
      confirmar: _nuevo ? 'Agregar' : 'Guardar',
    );
    if (!ok || !mounted) return;
    setState(() => _guardando = true);
    final repo = ref.read(menuRepoProvider);
    try {
      if (_nuevo) {
        await repo.crear(
          categoria: _categoria,
          nombre: nombre,
          descripcion: _descripcion.text.trim(),
          centavos: precio,
          disponible: _activo,
          receta: receta,
        );
      } else {
        await repo.guardar(
          _p!,
          _v,
          centavos: precio,
          disponible: _activo,
          receta: receta,
          nombre: _editaNombre ? nombre : null,
          descripcion: _editaNombre ? _descripcion.text.trim() : null,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      // Aquí y no en la franja de arriba: el diálogo la taparía.
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = mensajeDeError(e);
        });
      }
    }
  }

  Future<void> _eliminar() async {
    final ok = await confirmar(
      context,
      titulo: '¿Eliminar ${_p!.nombre}?',
      mensaje: 'Se quita del menú. No se puede deshacer.',
      confirmar: 'Eliminar',
      peligro: true,
    );
    if (!ok || !mounted) return;
    setState(() => _guardando = true);
    try {
      await ref.read(menuRepoProvider).eliminar(_p!);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = mensajeDeError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      _nuevo
          ? 'Agregar producto'
          : [Menu.nombreCompleto(_p!), ?_v?.nombre].join(' '),
    ),
    content: SizedBox(
      width: 520,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 8),
            if (_nuevo) ...[
              ChipsSeleccion<CategoriaMenu>(
                opciones: DialogoProducto.categorias,
                elegido: _categoria,
                etiqueta: (c) => c.etiqueta,
                onElegir: (c) => setState(() => _categoria = c),
              ),
              const SizedBox(height: 16),
            ],
            if (_editaNombre) ...[
              TextField(
                controller: _nombre,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Nombre'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _descripcion,
                textCapitalization: TextCapitalization.sentences,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Descripción (opcional)',
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _precio,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Precio',
                prefixText: r'$',
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Disponible'),
              subtitle: const Text(
                'Apágalo si se acabó: no aparecerá al tomar pedidos',
              ),
              value: _activo,
              onChanged: (v) => setState(() => _activo = v),
            ),
            const EncabezadoSeccion(
              'Insumos que gasta',
              padding: EdgeInsets.fromLTRB(0, 16, 0, 4),
            ),
            ..._seccionReceta(context),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!, style: TextStyle(color: context.alerta)),
              ),
            if (!_nuevo && _p!.creadoEnApp) ...[
              const SizedBox(height: 16),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: context.alerta),
                onPressed: _guardando ? null : _eliminar,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Eliminar producto'),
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
        onPressed: _guardando || _receta == null ? null : _guardar,
        child: Text(_nuevo ? 'Agregar' : 'Guardar'),
      ),
    ],
  );

  List<Widget> _seccionReceta(BuildContext context) {
    final suave = TextStyle(color: context.colores.onSurfaceVariant);
    if (_errorCarga != null) {
      return [
        Text(_errorCarga!, style: TextStyle(color: context.alerta)),
        TextButton(onPressed: _cargar, child: const Text('Reintentar')),
      ];
    }
    final receta = _receta;
    if (receta == null) return const [Cargando()];
    return [
      Text(
        _p?.esCombo ?? false
            ? 'Lo que se elige en el combo ya descuenta sus insumos. Agrega aquí solo lo '
                  'extra, como una bolsa.'
            : 'Se descuentan del inventario cada vez que se vende uno.',
        style: suave,
      ),
      const SizedBox(height: 8),
      for (final l in receta)
        Padding(
          key: ObjectKey(l),
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l.insumo.nombre,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 104,
                child: TextField(
                  controller: l.texto,
                  textAlign: TextAlign.end,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: '0',
                    suffixText: ' ${l.insumo.unidad.abreviaturaReceta}',
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Quitar ${l.insumo.nombre}',
                onPressed: () => setState(() => receta.remove(l)),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
      if (_insumos.isEmpty)
        Text(
          'Todavía no hay insumos. Agrégalos en Inventario y luego asígnalos aquí.',
          style: suave,
        )
      else
        TextButton.icon(
          onPressed: _agregarInsumo,
          icon: const Icon(Icons.add),
          label: const Text('Agregar insumo'),
        ),
    ];
  }
}

/// Lista de insumos con buscador.
class _ElegirInsumo extends StatefulWidget {
  const _ElegirInsumo(this.insumos);

  final List<Insumo> insumos;

  @override
  State<_ElegirInsumo> createState() => _ElegirInsumoState();
}

class _ElegirInsumoState extends State<_ElegirInsumo> {
  String _busca = '';

  @override
  Widget build(BuildContext context) {
    final lista = [
      for (final i in widget.insumos)
        if (i.nombre.toLowerCase().contains(_busca.trim().toLowerCase())) i,
    ];
    return AlertDialog(
      title: const Text('Elige un insumo'),
      content: SizedBox(
        width: 420,
        height: 420,
        child: Column(
          children: [
            TextField(
              decoration: const InputDecoration(
                labelText: 'Buscar',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (t) => setState(() => _busca = t),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: lista.isEmpty
                  ? const Mensaje('No hay más insumos con ese nombre.')
                  : ListView(
                      children: [
                        for (final i in lista)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(i.nombre),
                            subtitle: Text(
                              '${i.categoria.etiqueta} · hay ${formatearCantidad(i.cantidad, i.unidad)}',
                            ),
                            onTap: () => Navigator.pop(context, i),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }
}
