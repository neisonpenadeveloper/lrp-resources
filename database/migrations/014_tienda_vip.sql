-- Tiendas VIP (lrp_tienda_vip) -- propiedad asignada por admin (perk de
-- donación real, sin precio in-game), stock/precio por producto persistente.
CREATE TABLE IF NOT EXISTS lrp_tiendas_vip (
    id             INT NOT NULL,
    character_id   INT NULL,
    PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS lrp_tiendas_vip_stock (
    tienda_id         INT NOT NULL,
    producto          VARCHAR(32) NOT NULL,
    stock             INT NOT NULL DEFAULT 0,
    precio_venta      INT NOT NULL DEFAULT 0,
    cajas_pendientes  INT NOT NULL DEFAULT 0,
    PRIMARY KEY (tienda_id, producto)
);

INSERT IGNORE INTO lrp_tiendas_vip (id, character_id) VALUES (1, NULL);
INSERT IGNORE INTO lrp_tiendas_vip_stock (tienda_id, producto, stock, precio_venta, cajas_pendientes)
VALUES
    (1, 'burger', 0, 20, 0),
    (1, 'water',  0, 5,  0);
