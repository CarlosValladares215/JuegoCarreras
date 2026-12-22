# Formula Uno: telemetría y carreras 3D (offline-first)

Proyecto didáctico con backend **Rust en 3 capas** (`axum`, `sqlx`, PostgreSQL) y app móvil **Flutter offline-first** (`sqflite`, `http`, `uuid`, `webview_flutter`, `audioplayers`) con motor **3D Three.js 100% offline** ejecutando el monoplaza **`car.glb` real modelado en Blender 5.3**.

## Arquitectura de la solución

### 1. Vista general de extremo a extremo

```mermaid
flowchart LR
    subgraph BLENDER["Autoría 3D (offline)"]
        B["Blender 5.3 + blenderwright"] --> GLB["car.glb (213 KB, 9 PBR)"]
    end

    subgraph MOBILE["App Móvil Flutter (offline-first)"]
        UI["Screens y Widgets (Garaje, Carrera, Clasificación)"]
        CTRL["RaceController (lógica y sync)"]
        AUDIO["RaceAudio (audioplayers + 9 WAV locales)"]
        SRV["LocalAssetServer (127.0.0.1 loopback)"]
        WEB["WebView Three.js (showroom.html / race_3d.html)"]
        SQLITE[("SQLite local (sqflite v2)")]

        UI --> CTRL
        UI --> AUDIO
        UI --> WEB
        SRV --> WEB
        GLB -. "Empaquetado en APK" .-> SRV
        CTRL <--> SQLITE
    end

    subgraph VM["VM Docker Compose (puerto 8080)"]
        PRES["presentation/ (Axum HTTP)"]
        BUS["business/ (RaceService + trait RaceRepository)"]
        PERS["persistence/ (PgRaceRepository / SQLx)"]
        PG[("PostgreSQL 16")]

        PRES --> BUS
        PERS --> BUS
        PERS <--> PG
    end

    CTRL -- "HTTP JSON (POST /sync/batch, GET /leaderboard)" --> PRES
```

### 2. Backend Rust en 3 capas (dependencia en un solo sentido)

```mermaid
flowchart TD
    M["main.rs (conecta capas y corre migraciones)"]
    P["presentation/ (axum, DTOs JSON, códigos HTTP 200/201/409/422)"]
    B["business/ (reglas de dominio y trait RaceRepository - sin axum ni sqlx)"]
    D["persistence/ (sqlx::query, ON CONFLICT DO NOTHING)"]
    DB[("PostgreSQL 16 (drivers, tracks, laps)")]
    MEM["InMemoryRaceRepository (cargo test sin BD)"]

    M --> P
    M --> B
    M --> D
    P --> B
    D --> B
    MEM -. "solo pruebas" .-> B
    D <--> DB
```

### 3. Flujo de sincronización offline-first

```mermaid
sequenceDiagram
    actor J as Jugador (móvil)
    participant A as RaceScreen / Three.js
    participant C as RaceController
    participant S as SQLite (local)
    participant API as Backend Rust (:8080)
    participant DB as PostgreSQL

    Note over J,S: Modo avión (sin conexión)
    J->>A: Completa vuelta o carrera 3D
    A->>C: finish(bestLapMs)
    C->>S: INSERT lap (UUID v4, sync_status = pending)
    J->>C: Abre Clasificación
    C->>S: Lee leaderboard_cache + vueltas pending
    S-->>J: Muestra ranking al instante (marca Provisional)

    Note over J,DB: Recupera conexión y pulsa Sincronizar
    J->>C: Sincronizar
    C->>S: SELECT laps WHERE sync_status = pending
    C->>API: POST /sync/batch (lotes de hasta 500)
    API->>DB: INSERT ... ON CONFLICT (id) DO NOTHING
    API-->>C: 200 OK (accepted / duplicate / rejected)
    C->>S: Actualiza estado (synced / rejected + motivo)
    C->>API: GET /leaderboard?track_id=...&updated_after=server_time
    API-->>C: changed + entries + nuevo server_time (-5 s)
    C->>S: Transacción única: guarda caché + server_time
```

- **`backend/src/business/`**: `RaceService`, trait `RaceRepository`, `MIN_LAP_MS = 40_000`, `MAX_BATCH_SIZE = 500`, validación del catálogo (12 pilotos y 3 circuitos), idempotencia por `UUID v4`, desempate (`best_lap_ms` → `recorded_at` → `id`), puntos F1 (`25, 18, 15, 12, 10, 8, 6, 4, 2, 1`, `0` desde el 11.º) y `server_time` capturado **antes** de consultar (`Utc::now() - 5 s`). **Sin imports de `axum` ni `sqlx`.**
- **`backend/src/persistence/`**: `PgRaceRepository` con `sqlx::query` (compila sin BD activa), migración automática al arrancar (`0001_create_laps.sql`) e inserción atómica `ON CONFLICT (id) DO NOTHING`.
- **`backend/src/presentation/`**: rutas HTTP (`GET /health`, `POST /laps`, `POST /sync/batch`, `GET /leaderboard`), DTOs JSON y errores unificados `{ "error": { "code": "...", "message": "..." } }`.
- **`mobile/`**: separación estricta entre UI, lógica y datos (los widgets no ejecutan SQL ni HTTP). Sirve localmente **Three.js + `GLTFLoader` + `car.glb`** desde `127.0.0.1` mediante `LocalAssetServer`, por lo que todo el apartado 3D y el audio funcionan **100% en modo avión**.

## Árbol de carpetas

```text
.
├── backend/
│   ├── Cargo.lock
│   ├── Cargo.toml
│   ├── Dockerfile
│   ├── migrations/
│   │   └── 0001_create_laps.sql        # Tablas drivers, tracks, laps + catálogo fijo (12 pilotos, 3 circuitos)
│   └── src/
│       ├── business/
│       │   └── mod.rs                  # Reglas de dominio, traits y 5 pruebas unitarias en memoria
│       ├── persistence/
│       │   └── mod.rs                  # PgRaceRepository (sqlx::query + ON CONFLICT DO NOTHING)
│       ├── presentation/
│       │   └── mod.rs                  # Endpoints HTTP, DTOs y errores JSON uniformes
│       └── main.rs                     # Conecta capas y ejecuta migraciones
├── mobile/
│   ├── android/                        # minSdk 24 + network_security_config.xml (HTTP solo dev local)
│   ├── ios/                            # io.flutter.embedded_views_preview = true
│   ├── assets/
│   │   ├── audio/                      # Efectos y música synthwave offline (.wav)
│   │   │   ├── boost.wav
│   │   │   ├── countdown.wav
│   │   │   ├── crash.wav
│   │   │   ├── explosion.wav
│   │   │   ├── finish.wav
│   │   │   ├── go.wav
│   │   │   ├── music_race.wav          # Loop continuo 132 BPM
│   │   │   ├── shield.wav
│   │   │   └── star.wav
│   │   ├── models/
│   │   │   └── car.glb                 # Monoplaza F1 low-poly exportado desde Blender 5.3
│   │   └── web/                        # Runtime Three.js 0.160 empaquetado sin CDN
│   │       ├── BufferGeometryUtils.js
│   │       ├── GLTFLoader.js
│   │       ├── race_3d.html            # Carrera 3D vertical: 12 autos, IAs, obstáculos y explosiones
│   │       ├── showroom.html           # Showroom 3D de estudio con cambio de color en vivo
│   │       └── three.module.min.js
│   ├── lib/
│   │   ├── audio/
│   │   │   └── race_audio.dart         # Reproductor offline (audioplayers) con control de mute y música
│   │   ├── data/
│   │   │   ├── catalog.dart            # 12 pilotos (stats + IA) y 3 circuitos idénticos al backend
│   │   │   ├── lap_store.dart          # Interfaz LapStore + SqliteLapStore (v2 con transacciones)
│   │   │   ├── levels.dart             # 5 niveles progresivos (vueltas, bots, daño)
│   │   │   └── models.dart             # DTOs y modelos locales
│   │   ├── game/
│   │   │   ├── local_asset_server.dart # Servidor HTTP loopback (127.0.0.1) para assets offline
│   │   │   ├── race_engine.dart        # Motor lógico/testeable de parrilla y progreso
│   │   │   └── track_data.dart         # Splines cerrados y escenografía de los 3 circuitos
│   │   ├── logic/
│   │   │   └── race_controller.dart    # Simulación, leaderboard offline y sync por lotes (≤500)
│   │   ├── screens/
│   │   │   ├── home_screen.dart        # Garaje 3D, selector de piloto/circuito/nivel y stats
│   │   │   ├── leaderboard_screen.dart # Lectura siempre desde SQLite + etiqueta "Provisional"
│   │   │   └── race_screen.dart        # Carrera 3D vertical, controles táctiles, HUD y meta
│   │   ├── widgets/
│   │   │   └── f1_car_viewer.dart      # Showroom 3D fluido con EagerGestureRecognizer y respaldo 2D
│   │   └── main.dart                   # Tema oscuro F1
│   ├── test/
│   │   ├── sync_controller_test.dart   # MockClient: éxito, rechazo parcial y fallo de red
│   │   └── widget_test.dart            # UI, niveles, stats/IAs, pistas y verificación del .glb
│   └── pubspec.yaml
├── docker-compose.yml                  # PostgreSQL 16 + API Rust en puerto 8080
└── README.md
```

## Apartado 3D (Blender + Three.js offline)

- El monoplaza **`car.glb`** (`213 KB`, `2 372` vértices, `2 124` caras, `9` materiales PBR, `0` defectos de topología) fue modelado en **Blender 5.3** mediante el servidor MCP **`blenderwright`**, con transformaciones aplicadas y neumáticos apoyados en `Z = 0`.
- El archivo editable se guarda fuera del control de versiones en `tools/blender-mcps/f1_car.blend` (excluido por `.gitignore`).
- En **`showroom.html`**, el auto gira sobre una plataforma circular limpia con sombra de contacto en textura (sin `shadowMap` por frame para evitar lag) y se repinta en vivo según el piloto elegido.
- En **`race_3d.html`**, el mismo `car.glb` se clona **12 veces** (jugador + 11 bots) repintando sus materiales `F1_Red`, `F1_White` y `F1_Tire_Stripe` para cada escudería sobre 3 escenarios 3D distintos (**Costa Azul**, **Alpes** y **Desierto**).

## Características de juego

- **5 niveles progresivos (`NVL 1..5`)**: escalan vueltas (`2 → 5`), velocidad de bots, densidad de obstáculos, escudo inicial (`10 s → 4 s`) y multiplicador de daño (`0.75× → 1.80×`).
- **12 autos con rendimiento diferenciado**: `VEL`, `ACE`, `HP` (blindaje) y `MAN` distintos por escudería.
- **4 algoritmos clásicos de IA**:
  - `Perseguidor`: apunta directamente a tu auto para embestirte.
  - `Emboscador`: predice tu trayectoria futura y corta el paso.
  - `Evasivo`: se aparta al carril contrario si te acercas.
  - `Errático`: cambia de carril y ritmo aleatoriamente.
- **Salud, daño y explosiones 3D**:
  - Escudo de arranque por nivel y enfriamiento de daño (`0.42 s` jugador, `1.4 s` bots) para evitar destrucciones masivas al inicio.
  - Daño real al chocar por detrás incluso con Nitro normal; **solo el orbe raro de Invencibilidad (`6 s`, 1 por pista, respawn `45 s`)** permite embestir sin daño.
  - Todos los bots también usan **Nitro** en rectas y al pisar pads cian.
  - Los autos destruidos quedan carbonizados y sueltan **2 estrellas doradas giratorias** muy cerca (`+50 pts bonus` y `+15% Nitro`) para premiar el riesgo.
  - **Obstáculos estratégicos**: conos voladores con física, barreras de neumáticos, manchas de aceite, pads de Nitro y pads verdes de reparación (`+30 HP`).
- **Audio 100% offline**: `3-2-1-¡YA!`, choques, explosiones, estrellas, escudo, meta y música synthwave en bucle (`music_race.wav`, silenciable en vivo).

## Decisiones de diseño

- **Sin `Cargo.toml` en la raíz:** el repositorio no contenía un `cargo new` en la raíz, por lo que `backend/` se mantiene como crate autónomo.
- **Desacoplamiento para pruebas móviles:** `LapStore` abstrae SQLite para probar `RaceController` en memoria con `MockClient`.
- **Idempotencia estricta:** `POST /sync/batch` marca `accepted` y `duplicate` como `synced`, y `rejected` como `rejected` con su `reject_reason`.
- **Margen de reloj en servidor:** `server_time` se toma antes de consultar menos 5 segundos para no depender del reloj del teléfono.
- **Sincronización transaccional:** la app guarda la clasificación descargada y el nuevo `server_time` en una única transacción SQLite.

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

```bash
# Salud del servicio
curl http://localhost:8080/health

# Registrar una vuelta (201 nueva · 200 duplicada · 409 conflicto · 422 inválida)
curl -i -X POST http://localhost:8080/laps \
  -H "Content-Type: application/json" \
  -d '{
    "id": "11111111-1111-4111-8111-111111111111",
    "driver_id": "drv-01",
    "track_id": "trk-costa",
    "lap_ms": 71234,
    "recorded_at": "2026-01-01T12:00:00Z"
  }'

# Sincronizar lote (1 a 500 vueltas)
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

# Leaderboard completo y delta
curl "http://localhost:8080/leaderboard?track_id=trk-costa"
curl "http://localhost:8080/leaderboard?track_id=trk-costa&updated_after=2026-01-01T12:00:00Z"
```

## App móvil Flutter y proyección en clase

```powershell
cd mobile
flutter pub get
flutter analyze
flutter test
```

| Entorno | Comando |
| --- | --- |
| Emulador Android (por defecto) | `flutter run` (usa `http://10.0.2.2:8080`) |
| Simulador iOS | `flutter run --dart-define=API_URL=http://localhost:8080` |
| Teléfono físico / VM LAN | `flutter run --dart-define=API_URL=http://192.168.229.130:8080` |

Para proyectar tu teléfono en Windows por USB (funciona incluso con modo avión activado en el móvil):

```powershell
scrcpy --stay-awake --window-title "Formula Uno 3D"
```

En Android, `mobile/android/app/src/main/res/xml/network_security_config.xml` permite HTTP sin cifrar **solo** en desarrollo local (`localhost`, `127.0.0.1`, `10.0.2.2` y `192.168.229.130`). En producción usa HTTPS y elimina los dominios de desarrollo.
