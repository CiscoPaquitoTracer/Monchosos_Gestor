# Monchosos Gestor (Flutter)

App para llevar el día a día de **Monchosos**: pedidos, cobros, inventario, pronóstico de compras y resumen de ventas. Usa la misma base de datos en Supabase que la versión en Kotlin, [Gestor_Hamburgueseria](https://github.com/CiscoPaquitoTracer/Gestor_Hamburgueseria).

Una sola base de código para **Android** (APK firmado) y para **iPad, Chromebook y navegador** (PWA instalable).

## Cómo correrlo

1. Copia `env.example.json` como `env.json` y llena los valores (git lo ignora). `GOOGLE_IOS_CLIENT_ID` puede quedar vacío. En la laptop se usa la base de **pruebas** con `ENTORNO` en `pruebas` (franja amarilla); vacío es producción.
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

La app ya tiene login con Google, Inicio, Pedidos, Resumen, Gastos, Inventario y Menú. Falta publicar la primera versión.

## Documentación

- [CLAUDE.md](CLAUDE.md): arquitectura, convenciones y pendientes.
- [docs/CI_SETUP.md](docs/CI_SETUP.md): Jenkins, releases y despliegue web.
- [supabase/README.md](supabase/README.md): base de datos.
