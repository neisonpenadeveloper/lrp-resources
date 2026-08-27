-- Grupo 'banda' para ox_core -- primer nivel de organización criminal
-- (banda 5 miembros -> mafia 8 -> cartel 10, mismo patrón más adelante).
INSERT IGNORE INTO `ox_groups` (`name`, `label`, `type`, `hasAccount`)
VALUES ('banda', 'Banda', 'job', 1);

INSERT IGNORE INTO `ox_group_grades` (`group`, `grade`, `label`) VALUES
('banda', 1, 'Miembro'),
('banda', 2, 'Líder');
