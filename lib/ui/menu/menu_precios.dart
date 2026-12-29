import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../datos/formato.dart';
import '../../datos/menu/menu.dart';
import '../../estado/proveedores.dart';
import '../comun/componentes.dart';
import '../tema.dart';
import 'producto.dart';

class PantallaMenu extends ConsumerStatefulWidget {
  const PantallaMenu({super.key});

  @override
  ConsumerState<PantallaMenu> createState() => _PantallaMenuState();
}

class _PantallaMenuState extends ConsumerState<PantallaMenu> {
  CategoriaMenu _categoria = CategoriaMenu.burgers;

  /// Sin [p] es un producto nuevo.
  Future<void> _abrir([ProductoMenu? p, Variante? v]) async {
    final cambio = await showDialog<bool>(
      context: context,
      builder: (_) =>
          DialogoProducto(producto: p, variante: v, categoria: _categoria),
    );
    if (cambio == true) ref.read(menuProvider.notifier).refrescar();
  }

  @override
  Widget build(BuildContext context) {
    final productos = (ref.watch(menuProvider).valor ?? Menu.productos)
        .where((p) => p.categoria == _categoria)
        .toList();
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _abrir(),
        icon: const Icon(Icons.add),
        label: const Text('Agregar producto'),
      ),
      body: Column(
        children: [
          const SizedBox(height: 12),
          Centrado(
            child: ChipsSeleccion<CategoriaMenu>(
              desplazable: true,
              opciones: CategoriaMenu.values,
              elegido: _categoria,
              etiqueta: (c) => c.etiqueta,
              onElegir: (c) => setState(() => _categoria = c),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.read(menuProvider.notifier).refrescar(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  Centrado(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        'Toca un producto para cambiar su precio y los insumos que gasta. Los pedidos ya '
                        'hechos conservan su precio.',
                        style: TextStyle(
                          color: context.colores.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                  for (final p in productos)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Centrado(
                        child: Panel(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (p.variantes.isEmpty)
                                _FilaPrecio(
                                  titulo: Menu.nombreCompleto(p),
                                  precio: p.precio ?? 0,
                                  activo: p.activo,
                                  sinInsumos:
                                      !p.esCombo && !p.descuentaInsumos(null),
                                  onTap: () => _abrir(p),
                                )
                              else ...[
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    8,
                                    16,
                                    0,
                                  ),
                                  child: Text(
                                    Menu.nombreCompleto(p),
                                    style: context.textos.titleMedium,
                                  ),
                                ),
                                for (final v in p.variantes)
                                  _FilaPrecio(
                                    titulo: v.nombre,
                                    precio: v.precio,
                                    activo: v.activo && p.activo,
                                    sinInsumos: !p.descuentaInsumos(v),
                                    onTap: () => _abrir(p, v),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilaPrecio extends StatelessWidget {
  const _FilaPrecio({
    required this.titulo,
    required this.precio,
    required this.activo,
    required this.sinInsumos,
    required this.onTap,
  });

  final String titulo;
  final int precio;
  final bool activo;

  /// Al venderlo no se descuenta nada del inventario.
  final bool sinInsumos;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: activo ? 1 : 0.5,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo, style: context.textos.titleSmall),
                  if (!activo || sinInsumos)
                    Text(
                      [
                        if (!activo) 'No disponible',
                        if (sinInsumos) 'Sin insumos asignados',
                      ].join(' · '),
                      style: context.textos.bodySmall?.copyWith(
                        color: context.colores.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            Text(
              formatearCentavos(precio),
              style: context.textos.titleMedium?.copyWith(
                color: context.colores.primary,
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.edit, size: 18, color: context.colores.onSurfaceVariant),
          ],
        ),
      ),
    ),
  );
}
