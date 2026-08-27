-- Grupo de Mecánico para ox_core
INSERT IGNORE INTO `ox_groups` (`name`, `label`, `type`, `hasAccount`)
VALUES ('mechanic', 'Taller Mecánico', 'job', 1);

INSERT IGNORE INTO `ox_group_grades` (`group`, `grade`, `label`) VALUES
('mechanic', 1, 'Mecánico');
