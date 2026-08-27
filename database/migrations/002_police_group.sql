-- Grupo de Policía para ox_core
INSERT IGNORE INTO `ox_groups` (`name`, `label`, `type`, `hasAccount`)
VALUES ('police', 'Departamento de Policía', 'leo', 1);

INSERT IGNORE INTO `ox_group_grades` (`group`, `grade`, `label`) VALUES
('police', 1, 'Oficial'),
('police', 2, 'Detective'),
('police', 3, 'Sargento'),
('police', 4, 'Teniente'),
('police', 5, 'Capitán');
