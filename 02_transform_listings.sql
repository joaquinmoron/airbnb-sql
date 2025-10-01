/* =========================================================
   02_transform_listings.sql — BLOQUE 1: FILTRAR Y DEDUPLICAR
   ---------------------------------------------------------
   Objetivo:
     - Quitar registros con id = 0.
     - Dejar 1 fila por id (deduplicación) eligiendo la “mejor”:
         1) mayor number_of_reviews
         2) mayor price
         3) que tenga name no nulo
   Precondición:
     - stg_listings cargada (solapa 01) ✔
   Salida:
     - cur_listings_tmp (1 fila por id válido, sin id=0)
   ========================================================= */

DROP TABLE IF EXISTS cur_listings_tmp;

CREATE TABLE cur_listings_tmp AS
SELECT *
FROM (
  SELECT
      l.*,
      ROW_NUMBER() OVER (
        PARTITION BY l.id
        ORDER BY
          l.number_of_reviews DESC,
          l.price DESC,
          CASE WHEN l.name IS NULL THEN 0 ELSE 1 END DESC
      ) AS rn
  FROM stg_listings AS l
  WHERE l.id <> 0
) x
WHERE x.rn = 1;

/* =========================================================
   BLOQUE 1 — QA RÁPIDO
   ---------------------------------------------------------
   Chequeos:
     - filas_cur vs ids_unicos_cur deben ser iguales
     - ids_cero_cur debe ser 0
     - no deben quedar ids duplicados
   ========================================================= */

-- A) Filas totales y únicos
SELECT COUNT(*)              AS filas_cur        FROM cur_listings_tmp;
SELECT COUNT(DISTINCT id)    AS ids_unicos_cur   FROM cur_listings_tmp;

-- B) Sin id=0
SELECT SUM(id = 0)           AS ids_cero_cur     FROM cur_listings_tmp;

-- C) No deben quedar duplicados
SELECT id, COUNT(*) AS rep
FROM cur_listings_tmp
GROUP BY id
HAVING COUNT(*) > 1
LIMIT 10;

/* =========================================================
   02_transform_listings.sql — BLOQUE 2: NORMALIZAR Y LIMPIAR
   ---------------------------------------------------------
   Objetivo:
     - Generar tabla curada a partir de cur_listings_tmp.
     - Normalizar textos (TRIM) y sanear precio.
       * price_clean = NULL si price <= 0 o price es NULL
   Precondición:
     - cur_listings_tmp creado (BLOQUE 1) ✔
   Salida:
     - cur_listings_clean (misma granularidad: 1 fila por id)
   ========================================================= */

DROP TABLE IF EXISTS cur_listings_clean;

CREATE TABLE cur_listings_clean AS
SELECT
  id,
  host_id,
  TRIM(name)                   AS name,
  TRIM(description)            AS description,
  TRIM(neighbourhood_cleansed) AS neighbourhood_cleansed,
  TRIM(room_type)              AS room_type,
  TRIM(property_type)          AS property_type,
  CASE
    WHEN price IS NULL OR price <= 0 THEN NULL
    ELSE price
  END                          AS price_clean,
  minimum_nights,
  number_of_reviews,
  availability_365,
  TRIM(bed_type)               AS bed_type,
  TRIM(city)                   AS city,
  TRIM(state)                  AS state,
  TRIM(market)                 AS market
FROM cur_listings_tmp;

/* =========================================================
   BLOQUE 2 — QA RÁPIDO
   ---------------------------------------------------------
   Chequeos:
     - Misma cantidad de filas que cur_listings_tmp
     - price_clean sin negativos ni ceros
     - 1 fila por id
   ========================================================= */

-- A) Conteo
SELECT COUNT(*) AS filas_clean FROM cur_listings_clean;

-- B) Precio limpio: nulos/mín/máx
SELECT
  SUM(price_clean IS NULL) AS n_price_clean_null,
  MIN(price_clean)         AS min_price_clean,
  MAX(price_clean)         AS max_price_clean
FROM cur_listings_clean;

-- C) Unicidad por id
SELECT COUNT(DISTINCT id) AS ids_unicos_clean FROM cur_listings_clean;

/* =========================================================
   02_transform_listings.sql — BLOQUE 3: DIM_LISTING (final)
   ---------------------------------------------------------
   Objetivo:
     - Crear la dimensión final `dim_listing` para el modelo.
     - Usar clave sustituta `listing_key` (AUTO_INCREMENT).
     - Enforce: 1 fila por `listing_id` (UNIQUE).
   Fuente:
     - cur_listings_clean (BLOQUE 2) ✔
   Salida:
     - dim_listing (atributos descriptivos para PBI)
   ========================================================= */

DROP TABLE IF EXISTS dim_listing;

-- A) Crear estructura con PK surrogate y UNIQUE por listing_id
CREATE TABLE dim_listing (
  listing_key           INT NOT NULL AUTO_INCREMENT,
  listing_id            BIGINT NOT NULL,
  host_id               BIGINT NULL,
  name                  TEXT NULL,
  description           MEDIUMTEXT NULL,
  neighbourhood_cleansed VARCHAR(120) NULL,
  room_type             VARCHAR(60) NULL,
  property_type         VARCHAR(120) NULL,
  bed_type              VARCHAR(60) NULL,
  city                  VARCHAR(120) NULL,
  state                 VARCHAR(120) NULL,
  market                VARCHAR(120) NULL,
  minimum_nights        INT NULL,
  number_of_reviews     INT NULL,
  availability_365      INT NULL,
  price_clean           DECIMAL(12,2) NULL,
  CONSTRAINT pk_dim_listing PRIMARY KEY (listing_key),
  CONSTRAINT uk_dim_listing_listing_id UNIQUE (listing_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- B) Cargar desde la tabla curada
INSERT INTO dim_listing (
  listing_id, host_id, name, description, neighbourhood_cleansed,
  room_type, property_type, bed_type, city, state, market,
  minimum_nights, number_of_reviews, availability_365, price_clean
)
SELECT
  id, host_id, name, description, neighbourhood_cleansed,
  room_type, property_type, bed_type, city, state, market,
  minimum_nights, number_of_reviews, availability_365, price_clean
FROM cur_listings_clean;

/* =========================================================
   BLOQUE 3 — QA RÁPIDO (dim_listing)
   ---------------------------------------------------------
   Chequeos:
     - Cantidad = filas de cur_listings_clean (esperado: 23.740)
     - Unicidad por listing_id
     - Clave surrogate generada
     - Precios limpios sin negativos
   ========================================================= */

-- A) Conteo total
SELECT COUNT(*) AS filas_dim FROM dim_listing;

-- B) Unicidad por listing_id (debe = conteo total)
SELECT COUNT(DISTINCT listing_id) AS ids_unicos_dim FROM dim_listing;

-- C) Verificar surrogate key creada
SELECT MIN(listing_key) AS min_key, MAX(listing_key) AS max_key FROM dim_listing;

-- D) Sanidad de precio
SELECT
  SUM(price_clean IS NULL) AS n_price_null,
  MIN(price_clean)         AS min_price,
  MAX(price_clean)         AS max_price
FROM dim_listing;

-- CARGA / ACTUALIZACIÓN DE dim_listing (idempotente)
INSERT INTO dim_listing (
  listing_id, host_id, name, description, neighbourhood_cleansed,
  room_type, property_type, bed_type, city, state, market,
  minimum_nights, number_of_reviews, availability_365, price_clean
)
SELECT
  id, host_id, name, description, neighbourhood_cleansed,
  room_type, property_type, bed_type, city, state, market,
  minimum_nights, number_of_reviews, availability_365, price
FROM stg_listings
ON DUPLICATE KEY UPDATE
  host_id=VALUES(host_id),
  name=VALUES(name),
  description=VALUES(description),
  neighbourhood_cleansed=VALUES(neighbourhood_cleansed),
  room_type=VALUES(room_type),
  property_type=VALUES(property_type),
  bed_type=VALUES(bed_type),
  city=VALUES(city),
  state=VALUES(state),
  market=VALUES(market),
  minimum_nights=VALUES(minimum_nights),
  number_of_reviews=VALUES(number_of_reviews),
  availability_365=VALUES(availability_365),
  price_clean=VALUES(price_clean);


