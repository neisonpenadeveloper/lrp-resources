-- Corrige ox_group_grades para 'police': la migración 002 solo tenía 5
-- grados de prueba ("Oficial", "Detective"...) que nunca coincidieron con
-- los 12 rangos reales definidos en Config.Grados (lrp_police/shared/config.lua).
-- Esto hacía que /setjob con grado 6-12 fallara en silencio (ox_core
-- rechaza grados no registrados en ox_group_grades sin avisarle al admin).
INSERT INTO `ox_group_grades` (`group`, `grade`, `label`) VALUES
('police', 1,  'Cadete'),
('police', 2,  'Oficial III'),
('police', 3,  'Oficial II'),
('police', 4,  'Oficial I'),
('police', 5,  'Sargento II'),
('police', 6,  'Sargento I'),
('police', 7,  'Teniente II'),
('police', 8,  'Teniente I'),
('police', 9,  'Capitán II'),
('police', 10, 'Capitán I'),
('police', 11, 'Comandante'),
('police', 12, 'Jefe de Policía')
ON DUPLICATE KEY UPDATE label = VALUES(label);
