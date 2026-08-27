-- Migración 016 — Grupo 'staff' (2026-08-07)
-- Nivel intermedio, separado de 'admin'/'owner' -- por ahora solo habilita
-- el botón "Mostrar/Ocultar Estado" del súper menú (F10), etiqueta amarilla
-- "Equipo Staff" en vez de "ADMINISTRADOR". Pensado para crecer más
-- adelante con más permisos propios sin tocar 'admin'/'owner'.
-- Asignarlo a un personaje:
--   INSERT INTO character_groups (charId, name, grade, isActive) VALUES (X, 'staff', 1, 1);

INSERT IGNORE INTO ox_groups (name, label, type, hasAccount)
VALUES ('staff', 'Equipo Staff', 'admin', 0);

INSERT IGNORE INTO ox_group_grades (`group`, grade, label)
VALUES ('staff', 1, 'Staff');
