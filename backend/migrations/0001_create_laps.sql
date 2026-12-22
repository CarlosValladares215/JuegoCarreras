CREATE TABLE drivers (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    team TEXT NOT NULL
);

CREATE TABLE tracks (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL
);

CREATE TABLE laps (
    id UUID PRIMARY KEY,
    driver_id TEXT NOT NULL REFERENCES drivers (id),
    track_id TEXT NOT NULL REFERENCES tracks (id),
    lap_ms BIGINT NOT NULL CHECK (lap_ms > 40000),
    recorded_at TIMESTAMPTZ NOT NULL,
    received_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX laps_track_received_idx ON laps (track_id, received_at DESC);
CREATE INDEX laps_track_driver_time_idx ON laps (track_id, driver_id, lap_ms ASC, recorded_at ASC, id ASC);

INSERT INTO drivers (id, name, team) VALUES
    ('drv-01', 'Mateo Herrera', 'Scuderia Rosso'),
    ('drv-02', 'Valentina Cruz', 'Vortex Racing'),
    ('drv-03', 'Lukas Brenner', 'Apex Motorsport'),
    ('drv-04', 'Sofía Navarro', 'Solaris GP'),
    ('drv-05', 'Kenji Takahashi', 'Kuroda Speed'),
    ('drv-06', 'Clara Rossi', 'Veloce Corse'),
    ('drv-07', 'Diego Morales', 'Andes Team'),
    ('drv-08', 'Hannah Lindqvist', 'Nordic Arrow'),
    ('drv-09', 'Tiago Almeida', 'Atlântico F1'),
    ('drv-10', 'Nadia Benali', 'Mirage Racing'),
    ('drv-11', 'Oliver Grant', 'Albion GP'),
    ('drv-12', 'Camila Duarte', 'Pampa Racing');

INSERT INTO tracks (id, name) VALUES
    ('trk-costa', 'Circuito Costa Azul'),
    ('trk-alpes', 'Autódromo de los Alpes'),
    ('trk-desierto', 'Gran Premio del Desierto');
