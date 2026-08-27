-- Grupo 'ems' para ox_core -- servicio médico.
INSERT IGNORE INTO `ox_groups` (`name`, `label`, `type`, `hasAccount`)
VALUES ('ems', 'Servicio Médico', 'job', 1);

INSERT IGNORE INTO `ox_group_grades` (`group`, `grade`, `label`) VALUES
('ems', 1, 'Paramédico'),
('ems', 2, 'Jefe de EMS');
