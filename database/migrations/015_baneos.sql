-- Migración 015 — Baneos temporales del súper menú de admin (2026-08-07)
-- Multi-identificador a propósito -- pedido explícito: un baneo no puede
-- evadirse creando personaje/cuenta nueva. 'license'/'license2' cambian
-- si alguien usa una cuenta Rockstar distinta, pero discord/steam/fivem
-- (Cfx.re) suelen ser más persistentes -- se guardan TODOS los que estén
-- disponibles al banear, y se chequea CUALQUIER coincidencia al conectar.

CREATE TABLE IF NOT EXISTS lrp_baneos (
    id          INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    license     VARCHAR(60)  NULL,
    license2    VARCHAR(60)  NULL,
    steam       VARCHAR(60)  NULL,
    discord     VARCHAR(60)  NULL,
    fivem       VARCHAR(60)  NULL,
    xbl         VARCHAR(60)  NULL,
    live        VARCHAR(60)  NULL,
    ip          VARCHAR(45)  NULL,
    player_name VARCHAR(60)  NOT NULL,
    reason      VARCHAR(255) NOT NULL DEFAULT 'Sin motivo especificado',
    banned_by   INT UNSIGNED NULL,
    banned_at   TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    expires_at  TIMESTAMP    NOT NULL,
    KEY idx_license  (license),
    KEY idx_license2 (license2),
    KEY idx_steam    (steam),
    KEY idx_discord  (discord),
    KEY idx_fivem    (fivem),
    KEY idx_ip       (ip)
);
