# Monchosos Gestor (Flutter)

App para llevar el día a día de **Monchosos**: pedidos, cobros, inventario, pronóstico de compras y resumen de ventas. Usa la misma base de datos en Supabase que la versión en Kotlin, [Gestor_Hamburgueseria](https://github.com/CiscoPaquitoTracer/Gestor_Hamburgueseria).

Se publica como **PWA instalable** para iPad, Chromebook y navegador. El **APK de Android** se descarga de los [releases del repo Kotlin](https://github.com/CiscoPaquitoTracer/Gestor_Hamburgueseria/releases).

## Cómo correrlo

1. Copia `env.example.json` como `env.json` y llena los valores (git lo ignora). `GOOGLE_IOS_CLIENT_ID` puede quedar vacío.
2. Ejecuta:

```bash
flutter pub get
flutter run --dart-define-from-file=env.json
```

## Pruebas

```bash
flutter analyze
flutter test
```

## Estado

La app ya tiene login con Google, Inicio, Pedidos, Resumen, Gastos, Inventario y Menú. Falta publicar la primera versión web.

## Documentación

- [CLAUDE.md](CLAUDE.md): arquitectura, convenciones y pendientes.
- [docs/CI_SETUP.md](docs/CI_SETUP.md): Jenkins y despliegue web.
- [supabase/README.md](supabase/README.md): base de datos.
