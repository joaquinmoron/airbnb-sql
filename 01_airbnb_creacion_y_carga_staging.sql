-- 1) Crear la base SOLO si no existe (charset y collation modernos)
CREATE DATABASE IF NOT EXISTS airbnb_sql
  DEFAULT CHARACTER SET utf8mb4
  DEFAULT COLLATE utf8mb4_0900_ai_ci;

-- 2) Usar la base
USE airbnb_sql;

/* ============================
   STAGING: LISTINGS
   ============================ */
DROP TABLE IF EXISTS stg_listings;
CREATE TABLE stg_listings (
  id                     BIGINT,
  host_id                BIGINT NULL,
  name                   TEXT NULL,
  description            TEXT NULL,
  neighbourhood_cleansed VARCHAR(120) NULL,
  room_type              VARCHAR(60) NULL,
  property_type          VARCHAR(120) NULL,
  price                  DECIMAL(12,2) NULL,
  minimum_nights         INT NULL,
  number_of_reviews      INT NULL,
  availability_365       INT NULL,
  bed_type               VARCHAR(60) NULL,
  city                   VARCHAR(120) NULL,
  state                  VARCHAR(120) NULL,
  market                 VARCHAR(120) NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

/* ============================
   STAGING: CALENDAR
   ============================ */
DROP TABLE IF EXISTS stg_calendar;
CREATE TABLE stg_calendar (
  listing_id      BIGINT,
  date            DATE,
  available       CHAR(1),                -- 't' / 'f' en el CSV
  price           DECIMAL(12,2) NULL,
  adjusted_price  DECIMAL(12,2) NULL,
  minimum_nights  DECIMAL(10,2) NULL,
  maximum_nights  DECIMAL(10,2) NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

/* ============================
   STAGING: REVIEWS
   ============================ */
DROP TABLE IF EXISTS stg_reviews;
CREATE TABLE stg_reviews (
  id            BIGINT,
  listing_id    BIGINT,
  date          DATE,
  reviewer_id   BIGINT,
  reviewer_name VARCHAR(255) NULL,
  comments      MEDIUMTEXT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;


-- =========================
-- LOAD STAGING: stg_listings
-- =========================
USE airbnb_sql;

TRUNCATE TABLE stg_listings;  -- seguro: stg_listings no tiene FKs

LOAD DATA LOCAL INFILE
  'C:\\Users\\PC\\Desktop\\ETAPA 1 DH - EDA\\Airbnb-EDA\\data\\clean\\listings_clean.csv'
INTO TABLE stg_listings
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ','  ENCLOSED BY '"'  ESCAPED BY '\\'
LINES  TERMINATED BY '\r\n'
IGNORE 1 LINES
-- el CSV trae ~101 columnas -> leemos todas en variables @c1..@c101
(@c1,@c2,@c3,@c4,@c5,@c6,@c7,@c8,@c9,@c10,
 @c11,@c12,@c13,@c14,@c15,@c16,@c17,@c18,@c19,@c20,
 @c21,@c22,@c23,@c24,@c25,@c26,@c27,@c28,@c29,@c30,
 @c31,@c32,@c33,@c34,@c35,@c36,@c37,@c38,@c39,@c40,
 @c41,@c42,@c43,@c44,@c45,@c46,@c47,@c48,@c49,@c50,
 @c51,@c52,@c53,@c54,@c55,@c56,@c57,@c58,@c59,@c60,
 @c61,@c62,@c63,@c64,@c65,@c66,@c67,@c68,@c69,@c70,
 @c71,@c72,@c73,@c74,@c75,@c76,@c77,@c78,@c79,@c80,
 @c81,@c82,@c83,@c84,@c85,@c86,@c87,@c88,@c89,@c90,
 @c91,@c92,@c93,@c94,@c95,@c96,@c97,@c98,@c99,@c100,@c101)
SET
  -- mapeo explícito de SOLO las columnas que usamos en la staging
  id                     = NULLIF(@c1,''),
  host_id                = NULLIF(@c17,''),
  name                   = NULLIF(@c5,''),
  description            = NULLIF(@c8,''),
  neighbourhood_cleansed = NULLIF(@c37,''),
  room_type              = NULLIF(@c49,''),
  property_type          = NULLIF(@c48,''),
  bed_type               = NULLIF(@c54,''),
  city                   = NULLIF(@c38,''),
  state                  = NULLIF(@c39,''),
  market                 = NULLIF(@c41,''),
  minimum_nights         = NULLIF(@c64,''),
  number_of_reviews      = NULLIF(@c79,''),
  availability_365       = NULLIF(@c77,''),
  -- limpiamos price textual -> número
  price = NULLIF(REPLACE(REPLACE(REPLACE(@c57,'$',''),'AR$',''),',',''), '');
;

-- QA mínimo (opcional)
SELECT COUNT(*) AS filas_stg,
       SUM(city IS NULL)  AS city_nulls,
       SUM(state IS NULL) AS state_nulls
FROM stg_listings;



/* ================
   LOAD: CALENDAR
   ================ */
LOAD DATA LOCAL INFILE
  'C:\\Users\\PC\\Desktop\\ETAPA 1 DH - EDA\\Airbnb-EDA\\data\\clean\\calendar_clean.csv'
INTO TABLE stg_calendar
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ','  ENCLOSED BY '"'  ESCAPED BY '\\'
LINES  TERMINATED BY '\r\n'
IGNORE 1 LINES
(
  listing_id,
  date,
  available,
  price,
  adjusted_price,
  minimum_nights,
  maximum_nights
);

/* ================
   LOAD: REVIEWS
   ================ */
LOAD DATA LOCAL INFILE
  'C:\\Users\\PC\\Desktop\\ETAPA 1 DH - EDA\\data\\clean\\reviews_clean.csv'
INTO TABLE stg_reviews
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ','  ENCLOSED BY '"'  ESCAPED BY '\\'
LINES  TERMINATED BY '\r\n'
IGNORE 1 LINES
(
  id,
  listing_id,
  date,
  reviewer_id,
  reviewer_name,
  comments
);

/* 4.1 — Cantidad de filas por tabla */
SELECT 'stg_listings' AS tabla, COUNT(*) AS total FROM stg_listings
UNION ALL
SELECT 'stg_calendar', COUNT(*) FROM stg_calendar
UNION ALL
SELECT 'stg_reviews' , COUNT(*) FROM stg_reviews;

/* 4.2 — Muestras visuales (primeras 5 filas) */
SELECT * FROM stg_listings LIMIT 5;
SELECT * FROM stg_calendar LIMIT 5;
SELECT * FROM stg_reviews  LIMIT 5;

/* 4.3 — Duplicados en listings (ids repetidos) */
SELECT id, COUNT(*) AS repeticiones
FROM stg_listings
GROUP BY id
HAVING COUNT(*) > 1
ORDER BY repeticiones DESC
LIMIT 20;

/* 4.4 — % de disponibilidad en calendar (valores de 'available') */
SELECT available, COUNT(*) AS total
FROM stg_calendar
GROUP BY available;

/* 4.5 — Rango de fechas en calendar y reviews */
SELECT MIN(date) AS min_date, MAX(date) AS max_date FROM stg_calendar;
SELECT MIN(date) AS min_date, MAX(date) AS max_date FROM stg_reviews;

/* 4.6 — Chequeos rápidos de precios (outliers / nulos) */
SELECT
  SUM(price IS NULL)         AS precios_nulos,
  MIN(price)                 AS min_price,
  MAX(price)                 AS max_price,
  AVG(price)                 AS avg_price
FROM stg_listings;

/* 4.7 — Campos clave nulos en cada tabla */
SELECT
  SUM(id IS NULL)              AS id_nulos,
  SUM(host_id IS NULL)         AS host_id_nulos,
  SUM(name IS NULL)            AS name_nulos
FROM stg_listings;

SELECT
  SUM(listing_id IS NULL)      AS listing_id_nulos,
  SUM(date IS NULL)            AS date_nulos
FROM stg_calendar;

SELECT
  SUM(id IS NULL)              AS id_nulos,
  SUM(listing_id IS NULL)      AS listing_id_nulos,
  SUM(date IS NULL)            AS date_nulos
FROM stg_reviews;
