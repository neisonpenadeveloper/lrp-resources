-- Migración 011 — Grupo 'admin' (2026-08-02)
-- En el VPS viejo este grupo se creó a mano por SSH y nunca quedó en las
-- migraciones -- por eso 9 comandos admin (/darvehiculo, /tp, /ropa,
-- /giveitem, /curar, /hora, etc.) validan getGroup('admin') y en una base
-- nueva fallaban todos. Esta migración lo deja versionado para siempre.
-- Asignarlo a un personaje:
--   INSERT INTO character_groups (charId, name, grade, isActive) VALUES (X, 'admin', 1, 1);

INSERT IGNORE INTO ox_groups (name, label, type, hasAccount)
VALUES ('admin', 'Administrador', 'admin', 0);

INSERT IGNORE INTO ox_group_grades (`group`, grade, label)
VALUES ('admin', 1, 'Admin');
