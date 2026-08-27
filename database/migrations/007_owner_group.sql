-- Grupo 'owner' -- exclusivo del dueño del server, separado de 'admin'.
-- Usado para restringir /setjob (asignar trabajos) a UNA sola persona, ni
-- siquiera otros admins pueden usarlo.
INSERT IGNORE INTO `ox_groups` (`name`, `label`, `type`, `hasAccount`)
VALUES ('owner', 'Dueño del servidor', 'admin', 0);

INSERT IGNORE INTO `ox_group_grades` (`group`, `grade`, `label`) VALUES
('owner', 1, 'Dueño');
