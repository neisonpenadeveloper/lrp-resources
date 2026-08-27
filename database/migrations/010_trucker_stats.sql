-- Estadísticas del trabajo de camionero por personaje.
CREATE TABLE IF NOT EXISTS lrp_trucker_stats (
    character_id          INT NOT NULL,
    nivel                 INT NOT NULL DEFAULT 1,
    experiencia           INT NOT NULL DEFAULT 0,
    total_ganado          INT NOT NULL DEFAULT 0,
    kilometros            INT NOT NULL DEFAULT 0,
    misiones_completadas  INT NOT NULL DEFAULT 0,
    PRIMARY KEY (character_id)
);
