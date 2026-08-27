-- Migración 017 — Rango "Jefe de Mecánica" del taller (2026-08-07)
-- Grado 2 del grupo 'mechanic' ("Jefe de Mecánica" / dueño) -- separado
-- de los trabajadores (grado 1, "Mecánico"). Solo el grado 2 puede abrir
-- el banco del taller (ver/retirar de la cuenta compartida
-- Ox.GetGroupAccount('mechanic')).

INSERT IGNORE INTO ox_group_grades (`group`, grade, label)
VALUES ('mechanic', 2, 'Jefe de Mecánica');
