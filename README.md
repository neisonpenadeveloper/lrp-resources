# LRP Resources

Módulos propios de un servidor de rol multijugador: identidad de personajes, economía, empleos, vehículos y facciones, sobre una arquitectura cliente–servidor orientada a eventos con persistencia en MySQL.

![Lua](https://img.shields.io/badge/Lua-24k%20líneas-2C2D72?logo=lua&logoColor=white)
![MySQL](https://img.shields.io/badge/MySQL-17%20migraciones-4479A1?logo=mysql&logoColor=white)
![Módulos](https://img.shields.io/badge/módulos-27-0E6E6B)

---

## Qué contiene este repositorio

**Solo el código que escribí.** No incluye recursos de terceros, modelos ni texturas del juego, ni la configuración del servidor. Esa separación es deliberada: los assets y los recursos de terceros tienen sus propias licencias y no me corresponde redistribuirlos.

| | |
|---|---|
| Módulos | **27** |
| Líneas de código | **~25.400** (Lua, HTML, CSS, JS, SQL) |
| Migraciones de base de datos | **17**, numeradas y versionadas |
| Archivos de servidor / cliente | 38 / 44 |

---

## Arquitectura

Cada módulo es una unidad independiente que declara sus dependencias y sus archivos en un `fxmanifest.lua`, y separa estrictamente lo que corre en el servidor de lo que corre en la máquina del jugador.

```
modulo/
├── fxmanifest.lua     Declaración: dependencias, archivos, orden de carga
├── server/            Lógica autoritativa. Único punto con acceso a la BD
├── client/            Interfaz, controles y presentación
└── html/              Interfaces NUI cuando el módulo las necesita
```

**El servidor es la autoridad.** Los 187 accesos a base de datos viven exclusivamente en `server/`. El cliente nunca consulta ni escribe: pide, y el servidor decide. Es la misma razón por la que en un e-commerce el precio no lo pone el navegador — si el cliente pudiera escribir en la base de datos, cualquiera se daría dinero infinito.

**La comunicación es por eventos**, en los dos sentidos:

| Mecanismo | Usos | Para qué |
|---|---|---|
| `TriggerServerEvent` | 119 | El cliente pide algo al servidor |
| `TriggerClientEvent` | 184 | El servidor notifica a uno o varios clientes |
| `RegisterNetEvent` | 171 | Declaración de los manejadores en ambos lados |

Las consultas usan la forma `await` (`MySQL.query.await`, `MySQL.update.await`) para escribir lógica secuencial legible sin anidar callbacks.

---

## Módulos por dominio

### `core/` — Base del sistema
| Módulo | Qué resuelve |
|---|---|
| `lrp_core` | Necesidades del personaje, radar, controles, tiempo, perfil, comandos |
| `lrp_banking` | Cuentas, saldos y transferencias |
| `lrp_hud` | Interfaz de estado del jugador |
| `lrp_logs` | Registro de eventos del servidor |
| `lrp_loading` | Pantalla de carga |

### `players/` — Identidad y pertenencias
`lrp_characters` (creación y persistencia de personajes) · `lrp_clothing` y `lrp_wardrobe` (apariencia y guardarropa con conjuntos guardados) · `lrp_garages` (garajes) · `lrp_carlock` (cierre de vehículos) · `lrp_armeria_test`

### `jobs/` — Empleos
`lrp_police` y `lrp_ems` (facciones con jerarquías y uniformes) · `lrp_mechanic` (taller con dueño y grados) · `lrp_trucker` (con estadísticas persistentes) · `lrp_pizza` · `lrp_basura` · `lrp_tienda_vip`

### `vehicles/` — Vehículos
`lrp_dealership` (concesionario) · `lrp_autos` · `lrp_gasolina` (consumo de combustible) · `lrp_vehiculodano` (daño persistente)

### `illegal/` — Economía paralela
`lrp_gangs` (bandas con jerarquías) · `lrp_drogas` · `lrp_armas_ilegales` · `lrp_robos` · `lrp_vendedor_bolsas`

---

## Base de datos

17 migraciones numeradas en `database/migrations/`. Cada cambio de esquema es un archivo nuevo, nunca una edición del anterior: así el esquema se puede reconstruir desde cero en orden, y se sabe exactamente qué cambió y cuándo.

```
001_initial.sql              Esquema base
002_police_group.sql         Facción de policía
003_clothing.sql             Sistema de ropa
005_mechanic_group.sql       Facción de mecánicos
008_banda_group.sql          Facción de bandas
009_ems_group.sql            Facción de emergencias
010_trucker_stats.sql        Estadísticas de transportador
015_baneos.sql               Sistema de sanciones
017_mechanic_dueno_grade.sql Grado de dueño de taller
```

Tablas propias: `lrp_baneos`, `lrp_outfits`, `lrp_police_uniforms`, `lrp_tiendas_vip`, `lrp_tiendas_vip_stock`, `lrp_trucker_stats`, `player_outfits`, `player_outfit_codes`, `management_outfits`, `playerskins`.

El diseño de facciones sigue un patrón de **grupo + grado**: cada facción es un grupo con jerarquía numérica, y los permisos se derivan del grado en lugar de estar codificados por nombre de usuario. Agregar un rango nuevo es una fila, no un cambio de código.

---

## Cómo usar estos módulos

Están escritos para un servidor **FiveM** con `oxmysql` y un framework base de roles. No es un servidor completo ni pretende serlo: son las piezas que construí.

```bash
# 1. Copiar los módulos a la carpeta de recursos del servidor
# 2. Aplicar las migraciones en orden
mysql -u usuario -p base_de_datos < database/migrations/001_initial.sql
# ... y así hasta 017
# 3. Declararlos en server.cfg
ensure lrp_core
ensure lrp_banking
```

La configuración del servidor (`server.cfg`), las llaves y los webhooks **no están aquí y no deben estarlo**.

---

## Autor

**Neison Estiven Peña González** — Desarrollador
[GitHub](https://github.com/neisonpenadeveloper) · [LinkedIn](https://linkedin.com/in/neison-estiven) · [tiendasyk.store](https://tiendasyk.store)
