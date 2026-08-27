-- Migración 012 — Columna 'label' en lrp_vehicles (2026-08-02)
-- Se creó a mano en el VPS y nunca quedó en las migraciones -- sin ella,
-- /darvehiculo (y cualquier INSERT que la use) falla con "Unknown column
-- 'label'". El código de lrp_garages ya la espera (se rellena con el
-- nombre del modelo).

ALTER TABLE lrp_vehicles ADD COLUMN IF NOT EXISTS label VARCHAR(50) NULL DEFAULT NULL;
