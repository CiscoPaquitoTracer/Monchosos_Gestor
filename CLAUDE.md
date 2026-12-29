# Monchosos Gestor: contexto del proyecto

App en Flutter para administrar la hamburguesería "Monchosos" (Xochitepec, Morelos): pedidos, cobros, inventario, pronóstico y resumen de ventas. La usa una pareja, sin roles; abren de viernes a domingo.

Reemplaza a la app Kotlin [Gestor_Hamburgueseria](https://github.com/CiscoPaquitoTracer/Gestor_Hamburgueseria), que es el repo de referencia.

**Hay dos bases de datos en Supabase, una por ambiente:**

| Ambiente | Proyecto de Supabase | PWA | Datos |
|---|---|---|---|
| Producción | Monchosos Producción | `monchosos.pages.dev/app/` | Los reales del negocio |
| Pruebas | Monchosos Pruebas | `pruebas.monchosos.pages.dev/app/` | De prueba (la base original) |

La versión de pruebas se compila con `ENTORNO=pruebas` y muestra una franja amarilla. **La app Kotlin (1.0.8) sigue conectada a la base de pruebas.** Toda migración nueva va primero a pruebas y después a producción. En producción no se cargan los catálogos de ejemplo (insumos, proveedores, recetas, préstamos, activos).

## Plataformas

- **iPad, Chromebook y navegador:** PWA en `/app/`.
- **Android:** APK firmado (`com.monchosos.app`) que Jenkins publica en los releases de este repo desde `main`. La llave de la app Kotlin se perdió; desde la 2.0 se usa **una nueva, que no debe cambiar**. Quien tenga la 1.0.8 o anterior desinstala una vez (los datos están en Supabase). Hasta el primer release, la página de descarga ofrece el APK de Kotlin.
- La carpeta `ios/` existe, pero no hay build nativo de iOS en el CI.

## Estructura

| Carpeta | Contenido |
|---|---|
| `lib/datos/` | Modelos y lógica pura, con pruebas en `test/`. Dinero en centavos (`int`) |
| `lib/remoto/` | Configuración, login con Google y repositorios de Supabase |
| `lib/estado/` | Proveedores de Riverpod |
| `lib/ui/` | Pantallas: login, inicio, pedidos, resumen, gastos, inventario, menú |
| `lib/avisos/` | Aviso diario de reabasto (solo Android) |
| `supabase/` | Migraciones y pruebas de la base de datos ([README](supabase/README.md)) |
| `ci/`, `infra/jenkins/`, `Jenkinsfile` | CI/CD, solo con Jenkins ([guía](docs/CI_SETUP.md)) |
| `pagina/` | Página de descarga |

La estructura del menú (combos, categorías) está en `lib/datos/menu/menu.dart`; los precios, la disponibilidad, las recetas y los productos creados desde la app vienen de Supabase. Los del código se empatan por nombre: no se renombran. Producto y receta se guardan juntos con `guardar_producto` (migración 012).

## Comandos

```bash
flutter pub get
flutter run --dart-define-from-file=env.json   # env.json: copia de env.example.json con valores
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

## Convenciones

- Todo en español: código, commits y documentación.
- Commits con prefijo `[ADD]`, `[FIX]`, `[DOC]` o `[CONF]`. **Sin `Co-Authored-By` de Claude ni "Generated with Claude Code"**, tampoco en los PRs.
- Commit y push solo cuando Francisco lo pida.
- Ramas: `francisco` → PR → `develop` → PR → `main`. `main` y `develop` solo cambian por PR.
- Pedir permiso antes de cambiar datos o esquema en producción (`supabase db push`, `update`).
- Nunca editar una migración ya aplicada: crear una nueva. Las tablas nuevas llevan RLS `equipo_todo`, `REVOKE … FROM anon`, `SELECT interno.auditar('tabla');` (bitácora) y su prueba en `supabase/tests/pruebas.sql`.
- El repo es público: nada de credenciales, correos, Excels ni datos del negocio.
- Los widgets de Material se importan de `package:material_ui/material_ui.dart`, no de `package:flutter/material.dart` (obsoleto).
- Antes de pasar a `main`, probar el APK firmado en un teléfono real.
- Flutter va en la misma versión en la laptop y en `ci/Dockerfile`.

## Pendientes

- Primer release del APK y primer despliegue web (ver `docs/CI_SETUP.md`, pasos 3, 6 y 7).
- Costos y recetas reales: las de la base de pruebas son de ejemplo y producción no tiene. Se capturan en la app, en Menú.
- Captura de compras, corte de caja por turno, e imágenes del menú.
