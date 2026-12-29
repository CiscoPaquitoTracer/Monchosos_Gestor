import 'package:material_ui/material_ui.dart';

import '../tema.dart';

/// Franja fija arriba de toda la app en la versión de pruebas, para no confundirla con la
/// real: usa otra base de datos y lo que se captura ahí no cuenta.
class FranjaPruebas extends StatelessWidget {
  const FranjaPruebas({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const Material(
        color: Colores.mostaza,
        child: SafeArea(
          bottom: false,
          child: SizedBox(
            width: double.infinity,
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 4, horizontal: 12),
              child: Text(
                'PRUEBAS · Lo que captures aquí no es real',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colores.tinta,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
      // La franja ya ocupó el espacio de la barra de estado.
      Expanded(
        child: MediaQuery.removePadding(
          context: context,
          removeTop: true,
          child: child,
        ),
      ),
    ],
  );
}
