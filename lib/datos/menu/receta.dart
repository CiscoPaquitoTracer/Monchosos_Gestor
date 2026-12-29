import '../errores.dart';
import '../inventario/insumo.dart';

/// Lo que gasta un producto de un insumo cada vez que se vende.
class Ingrediente {
  const Ingrediente(this.insumo, this.cantidad);

  final Insumo insumo;

  /// En la unidad del insumo (kg, L o piezas), como se guarda en Supabase.
  final double cantidad;
}

/// En la receta se escribe en gramos y mililitros: "150 g" es más claro que "0.15 kg".
extension UnidadReceta on Unidad {
  String get abreviaturaReceta => switch (this) {
    Unidad.kilogramo => 'g',
    Unidad.litro => 'ml',
    Unidad.pieza => 'pz',
  };

  int get _porUnidad => this == Unidad.pieza ? 1 : 1000;
}

/// 0.15 kg → "150"; 2 pz → "2".
String textoReceta(double cantidad, Unidad unidad) =>
    (cantidad * unidad._porUnidad).round().toString();

/// "150" (g) → 0.15 kg. Solo números enteros mayores a 0: así "1,500" no se confunde con 1.5.
double leerReceta(String texto, Insumo insumo) {
  final t = texto.trim();
  final n = RegExp(r'^\d{1,6}$').hasMatch(t) ? int.parse(t) : 0;
  if (n == 0) {
    throw ErrorValidacion(
      'Escribe cuánto se usa de ${insumo.nombre} '
      '(${insumo.unidad.abreviaturaReceta}, sin decimales).',
    );
  }
  return n / insumo.unidad._porUnidad;
}

/// "150 g de Carne molida, 2 pz de Catsup en sobres".
String describirReceta(List<Ingrediente> receta) => receta
    .map(
      (i) =>
          '${textoReceta(i.cantidad, i.insumo.unidad)} '
          '${i.insumo.unidad.abreviaturaReceta} de ${i.insumo.nombre}',
    )
    .join(', ');
