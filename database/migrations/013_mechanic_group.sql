-- Migración 013 — Grupo 'mechanic' (2026-08-02)
-- Se creó a mano en el VPS y nunca quedó en las migraciones -- por eso
-- /setjob a mecánico "avisaba éxito" pero no asignaba nada de verdad en
-- una base nueva (target.setGroup fallaba en silencio sin el grupo base).

INSERT IGNORE INTO ox_groups (name, label, type, hasAccount)
VALUES ('mechanic', 'Taller Mecánico', 'job', 1);

INSERT IGNORE INTO ox_group_grades (`group`, grade, label)
VALUES ('mechanic', 1, 'Mecánico');
