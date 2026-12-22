# Formula Uno: telemetría y tiempos de vuelta (offline-first)

Proyecto didáctico con backend **Rust en 3 capas** (`axum`, `sqlx`, PostgreSQL) y app móvil **Flutter offline-first** (`sqflite`, `http`, `uuid`, visor 3D local con `model_viewer_plus` y modelo `.glb` exportado desde Blender 5.3).

## Arquitectura de la solución

```text
presentation (HTTP / Axum) ──► business (reglas + traits, sin Axum ni SQLx) ◄── persistence (PostgreSQL / SQLx)
```

- **`backend/src/business/`**: `RaceService`, `RaceRepository`, `MIN_LAP_MS = 40_000`, `MAX_BATCH_SIZE = 500`, idempotencia por UUID v4, desempate (`best_lap_ms` → `recorded_at` → `id`), puntuación F1 (`25, 18, 15, 12, 10, 8, 6, 4, 2, 1`, 0 desde el 11.º) y cálculo de `server_time` antes de consultar (`Utc::now() - 5s`).
- **`backend/src/persistence/`**: `PgRaceRepository` con `sqlx::query` (compila sin BD activa), migración automática al arrancar (`0001_create_laps.sql`) e inserción atómica `ON CONFLICT (id) DO NOTHING`.
- **`backend/src/presentation/`**: rutas HTTP (`GET /health`, `POST /laps`, `POST /sync/batch`, `GET /leaderboard`), DTOs JSON y errores unificados `{ "error": { "code": "...", "message": "..." } }`.
- **`mobile/`**: separación clara entre `data/` (`catalog.dart`, `models.dart`, `lap_store.dart`), `logic/` (`race_controller.dart`), `widgets/` (`f1_car_viewer.dart`) y `screens/` (`home_screen.dart`, `leaderboard_screen.dart`). Los widgets no ejecutan SQL ni HTTP.

## Árbol de carpetas

```text
.
├── backend/
│   ├── Cargo.lock
│   ├── Cargo.toml
│   ├── Dockerfile
│   ├── migrations/
│   │   └── 0001_create_laps.sql       # Tablas drivers, tracks, laps + catálogo fijo (12 pilotos, 3 circuitos)
│   └── src/
│       ├── business/
│       │   └── mod.rs                 # Reglas de dominio, traits y 5 pruebas unitarias en memoria
│       ├── persistence/
│       │   └── mod.rs                 # PgRaceRepository (sqlx::query + ON CONFLICT DO NOTHING)
│       ├── presentation/
│       │   └── mod.rs                 # Endpoints HTTP, DTOs y errores JSON uniformes
│       └── main.rs                    # Conecta capas y ejecuta migraciones
├── mobile/
│   ├── android/                       # minSdk 24 + network_security_config.xml (HTTP solo dev local)
│   ├── ios/                           # io.flutter.embedded_views_preview = true
│   ├── assets/
│   │   └── models/
│   │       └── car.glb                # Monoplaza F1 low-poly exportado desde Blender 5.3
│   ├── lib/
│   │   ├── data/
│   │   │   ├── catalog.dart           # Mismo catálogo fijo (12 pilotos, 3 circuitos)
│   │   │   ├── lap_store.dart         # Interfaz LapStore + SqliteLapStore (v2 con transacciones)
│   │   │   └── models.dart            # DTOs y modelos locales
│   │   ├── logic/
│   │   │   └── race_controller.dart   # Simulación, leaderboard offline + sincronización por lotes
│   │   ├── screens/
│   │   │   ├── home_screen.dart       # Selectores, visor 3D, vuelta simulada (~8s) y Sync
│   │   │   └── leaderboard_screen.dart# Lectura siempre desde SQLite + marca "Provisional"
│   │   ├── widgets/
│   │   │   └── f1_car_viewer.dart     # Visor 3D offline con respaldo estático si falla el .glb
│   │   └── main.dart
│   ├── test/
│   │   ├── sync_controller_test.dart  # Pruebas con MockClient (éxito, rechazo parcial, fallo de red)
│   │   └── widget_test.dart           # Prueba de widgets y verificación del asset local
│   └── pubspec.yaml
├── docker-compose.yml                 # PostgreSQL 16 + API Rust en puerto 8080
└── README.md
```

## Decisiones de diseño

- **Sin `Cargo.toml` en la raíz:** el repositorio actual no contenía un proyecto `cargo new` en la raíz, por lo que `backend/` se mantiene como crate autónomo (`backend/Cargo.toml`).
- **Desacoplamiento para pruebas móviles:** `LapStore` abstrae SQLite para probar `RaceController` con un repositorio en memoria y `MockClient` sin dependencias nativas extra.
- **Estado `duplicate` vs `rejected`:** el cliente marca `accepted` y `duplicate` como `synced`, y `rejected` como `rejected` guardando su `reject_reason`.
- **Margen de reloj en servidor:** `server_time` se toma **antes** de consultar la BD menos 5 segundos; el móvil lo reenvía como `updated_after` para no depender de su propio reloj.
- **Modelo 3D 100% offline:** `car.glb` (`213 KB`, 2 372 vértices, 2 124 caras, 9 materiales PBR, 0 defectos) fue modelado en Blender 5.3 mediante MCP `blenderwright` (fuente editable en `tools/blender-mcps/f1_car.blend`, excluido en `.gitignore`). `model_viewer_plus 1.9.3` incluye `model-viewer.min.js` localmente y `ar: false`, por lo que funciona en modo avión. Si el archivo faltara, `F1CarViewer` muestra una vista 2D de respaldo sin bloquear el registro de vueltas.
- **Catálogo fijo:** 12 pilotos (`drv-01`..`drv-12`) y 3 circuitos (`trk-costa`, `trk-alpes`, `trk-desierto`), idénticos en `0001_create_laps.sql` y `mobile/lib/data/catalog.dart`.

## Arrancar backend y pruebas

### Con Docker Compose (puerto `8080`)

```bash
docker compose up --build -d
```

### Pruebas unitarias y clippy (sin PostgreSQL)

```powershell
cd backend
cargo test
cargo clippy --all-targets -- -D warnings
```

## Ejemplos `curl`

### Salud del servicio

```bash
curl http://localhost:8080/health
```

### Registrar una vuelta (`POST /laps`)

- `201` nueva · `200` mismo `id` y mismos datos · `409` mismo `id` y datos distintos · `422` regla incumplida.

```bash
curl -i -X POST http://localhost:8080/laps \
  -H "Content-Type: application/json" \
  -d '{
    "id": "11111111-1111-4111-8111-111111111111",
    "driver_id": "drv-01",
    "track_id": "trk-costa",
    "lap_ms": 71234,
    "recorded_at": "2026-01-01T12:00:00Z"
  }'
```

### Sincronizar lote (`POST /sync/batch`, 1 a 500 vueltas)

```bash
curl -i -X POST http://localhost:8080/sync/batch \
  -H "Content-Type: application/json" \
  -d '{
    "laps": [
      {
        "id": "22222222-2222-4222-8222-222222222222",
        "driver_id": "drv-02",
        "track_id": "trk-costa",
        "lap_ms": 72500,
        "recorded_at": "2026-01-01T12:01:00Z"
      },
      {
        "id": "33333333-3333-4333-8333-333333333333",
        "driver_id": "drv-03",
        "track_id": "trk-costa",
        "lap_ms": 39999,
        "recorded_at": "2026-01-01T12:01:05Z"
      }
    ]
  }'
```

### Consultar leaderboard (`GET /leaderboard`)

```bash
# Clasificación completa
curl "http://localhost:8080/leaderboard?track_id=trk-costa"

# Delta usando el último server_time devuelto por el servidor
curl "http://localhost:8080/leaderboard?track_id=trk-costa&updated_after=2026-01-01T12:00:00Z"
```

## App móvil Flutter

### Instalar, analizar y probar

```powershell
cd mobile
flutter pub get
flutter analyze
flutter test
```

### Ejecutar con `API_URL`

| Entorno | Comando |
| --- | --- |
| Emulador Android (por defecto) | `flutter run` (usa `http://10.0.2.2:8080`) |
| Simulador iOS | `flutter run --dart-define=API_URL=http://localhost:8080` |
| Teléfono físico / VM LAN | `flutter run --dart-define=API_URL=http://192.168.229.130:8080` |

En Android, `mobile/android/app/src/main/res/xml/network_security_config.xml` permite HTTP sin cifrar **solo** para desarrollo local (`localhost`, `127.0.0.1`, `10.0.2.2` y `192.168.229.130`). En producción usa HTTPS y elimina los dominios de desarrollo.
