-- Outfit civil de cada personaje (guardado por la tienda de ropa)
CREATE TABLE IF NOT EXISTS lrp_outfits (
    character_id INT  NOT NULL,
    components   JSON NOT NULL DEFAULT '{}',
    props        JSON NOT NULL DEFAULT '{}',
    PRIMARY KEY (character_id)
);

-- Uniforme de servicio policial (guardado desde el casillero de comisaría)
CREATE TABLE IF NOT EXISTS lrp_police_uniforms (
    character_id INT  NOT NULL,
    components   JSON NOT NULL DEFAULT '{}',
    props        JSON NOT NULL DEFAULT '{}',
    PRIMARY KEY (character_id)
);
