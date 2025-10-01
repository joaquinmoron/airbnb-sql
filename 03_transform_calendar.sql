/* =========================================================
   03_transform_calendar.sql — BLOQUE 1: CURADO BÁSICO
   ---------------------------------------------------------
   Objetivo:
     - Crear tabla curada desde staging.
     - Normalizar disponibilidad y precios.
       * is_available = 1 si 'T', 0 si 'F' (case-insensitive)
       * price_clean y adjusted_price_clean = NULL si <= 0 o NULL
   Precondición:
     - stg_calendar cargada (solapa 01) ✔
     - dim_listing creada (para QA de huérfanos) ✔
   Salida:
     - cur_calendar_clean (listing_id + date, una fila por día)
   ========================================================= */

DROP TABLE IF EXISTS cur_calendar_clean;

CREATE TABLE cur_calendar_clean AS
SELECT
  c.listing_id,
  c.date,
  CASE WHEN UPPER(c.available) = 'T' THEN 1 ELSE 0 END AS is_available,
  CASE WHEN c.price          IS NULL OR c.price          <= 0 THEN NULL ELSE c.price          END AS price_clean,
  CASE WHEN c.adjusted_price IS NULL OR c.adjusted_price <= 0 THEN NULL ELSE c.adjusted_price END AS adjusted_price_clean,
  c.minimum_nights,
  c.maximum_nights
FROM stg_calendar AS c;

/* =========================================================
   BLOQUE 1 — QA RÁPIDO (calendar curado)
   ---------------------------------------------------------
   Chequeos:
     - Conteo de filas
     - Distribución de is_available (0/1)
     - Precios limpios sin negativos
     - Huérfanos vs dim_listing (debe ser 0 idealmente)
   ========================================================= */

-- A) Conteo
SELECT COUNT(*) AS filas_calendar_clean FROM cur_calendar_clean;

-- B) Distribución disponibilidad
SELECT is_available, COUNT(*) AS total
FROM cur_calendar_clean
GROUP BY is_available;

-- C) Precio limpio: nulos/mín/máx (ambos precios)
SELECT
  SUM(price_clean IS NULL)          AS n_price_null,
  MIN(price_clean)                  AS min_price,
  MAX(price_clean)                  AS max_price,
  SUM(adjusted_price_clean IS NULL) AS n_adj_price_null,
  MIN(adjusted_price_clean)         AS min_adj_price,
  MAX(adjusted_price_clean)         AS max_adj_price
FROM cur_calendar_clean;

-- D) Huérfanos (calendar que no existe en dim_listing)
SELECT COUNT(*) AS huérfanos
FROM cur_calendar_clean c
LEFT JOIN dim_listing d
  ON d.listing_id = c.listing_id
WHERE d.listing_id IS NULL;

/* =========================================================
   03_transform_calendar.sql — BLOQUE 2: OUTLIERS DE PRECIOS
   ---------------------------------------------------------
   Motivo:
     - Vimos max de price/adjusted_price ~ 6.6M (claramente outlier).
   Regla (simple y trazable):
     - Capear precios de calendar usando un umbral dinámico:
       CAP = 5 × MAX(price_clean) de dim_listing (hoy: 2028 → CAP=10140)
     - Si price_clean o adjusted_price_clean > CAP ⇒ NULL
   Precondición:
     - cur_calendar_clean creado (BLOQUE 1) ✔
     - dim_listing disponible ✔
   Salida:
     - cur_calendar_clean actualizado (sin precios desorbitados)
   ========================================================= */

-- Umbral dinámico
SET @max_listing_price := (SELECT IFNULL(MAX(price_clean), 0) FROM dim_listing);
SET @price_cap := @max_listing_price * 5;

-- Aplicar regla de cap
UPDATE cur_calendar_clean
SET price_clean = NULL
WHERE price_clean > @price_cap;

UPDATE cur_calendar_clean
SET adjusted_price_clean = NULL
WHERE adjusted_price_clean > @price_cap;

/* =========================================================
   BLOQUE 2 — QA RÁPIDO (post-cap)
   ---------------------------------------------------------
   Chequeos:
     - Ver CAP aplicado
     - Nuevos nulos en price/adjusted por capeo
     - Nuevos min/máx dentro de rango razonable
   ========================================================= */

-- A) Mostrar el CAP usado
SELECT @max_listing_price AS max_price_dim_listing,
       @price_cap        AS price_cap_aplicado;

-- B) Stats price_clean
SELECT
  SUM(price_clean IS NULL) AS n_price_null,
  MIN(price_clean)         AS min_price,
  MAX(price_clean)         AS max_price
FROM cur_calendar_clean;

-- C) Stats adjusted_price_clean
SELECT
  SUM(adjusted_price_clean IS NULL) AS n_adj_price_null,
  MIN(adjusted_price_clean)         AS min_adj_price,
  MAX(adjusted_price_clean)         AS max_adj_price
FROM cur_calendar_clean;

/* =========================================================
   03_transform_calendar.sql — BLOQUE 3: FACT_CALENDAR (final)
   ---------------------------------------------------------
   Objetivo:
     - Construir la tabla de hechos diaria uniendo calendar curado
       con la dimensión de listings.
     - Grano: 1 fila por (listing_key, date).
   Fuente:
     - cur_calendar_clean  ✔
     - dim_listing         ✔  (para obtener listing_key)
   Salida:
     - fact_calendar  (con PK compuesta y FK a dim_listing)
   ========================================================= */

DROP TABLE IF EXISTS fact_calendar;

CREATE TABLE fact_calendar (
  listing_key            INT         NOT NULL,
  date                   DATE        NOT NULL,
  is_available           TINYINT(1)  NOT NULL,
  price_clean            DECIMAL(12,2) NULL,
  adjusted_price_clean   DECIMAL(12,2) NULL,
  minimum_nights         DECIMAL(10,2) NULL,
  maximum_nights         DECIMAL(10,2) NULL,
  CONSTRAINT pk_fact_calendar PRIMARY KEY (listing_key, date),
  CONSTRAINT fk_fact_calendar_listing
    FOREIGN KEY (listing_key) REFERENCES dim_listing(listing_key)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

INSERT INTO fact_calendar (
  listing_key, date, is_available, price_clean, adjusted_price_clean,
  minimum_nights, maximum_nights
)
SELECT
  d.listing_key,
  c.date,
  c.is_available,
  c.price_clean,
  c.adjusted_price_clean,
  c.minimum_nights,
  c.maximum_nights
FROM cur_calendar_clean AS c
JOIN dim_listing      AS d
  ON d.listing_id = c.listing_id;

/* =========================================================
   03_transform_calendar.sql — BLOQUE 3A: DEDUP CALENDAR
   ---------------------------------------------------------
   Motivo: error 1062 por duplicados (listing_id, date).
   Regla:
     - is_available            → MAX()
     - price_clean             → MAX()
     - adjusted_price_clean    → MAX()
     - minimum_nights          → MIN()
     - maximum_nights          → MAX()
   Salida: cur_calendar_dedup (1 fila por listing_id+date)
   ========================================================= */

DROP TABLE IF EXISTS cur_calendar_dedup;

CREATE TABLE cur_calendar_dedup AS
SELECT
  listing_id,
  date,
  MAX(is_available)         AS is_available,
  MAX(price_clean)          AS price_clean,
  MAX(adjusted_price_clean) AS adjusted_price_clean,
  MIN(minimum_nights)       AS minimum_nights,
  MAX(maximum_nights)       AS maximum_nights
FROM cur_calendar_clean
GROUP BY listing_id, date;

/* =========================================================
   BLOQUE 3A — QA DEDUP
   ---------------------------------------------------------
   - ¿Cuántos pares tenían duplicados?
   - Filas antes vs después
   - Unicidad en dedup
   ========================================================= */

-- 1) Pares con duplicados en el original
SELECT COUNT(*) AS pares_con_duplicados
FROM (
  SELECT listing_id, date
  FROM cur_calendar_clean
  GROUP BY listing_id, date
  HAVING COUNT(*) > 1
) t;

-- 2) Filas: antes vs después
SELECT
  (SELECT COUNT(*) FROM cur_calendar_clean) AS filas_antes,
  (SELECT COUNT(*) FROM cur_calendar_dedup) AS filas_despues;

-- 3) Verificación de unicidad en la dedup (debe dar 0)
SELECT COUNT(*) AS duplicados_en_dedup
FROM (
  SELECT listing_id, date, COUNT(*) c
  FROM cur_calendar_dedup
  GROUP BY listing_id, date
  HAVING COUNT(*) > 1
) x;

/* =========================================================
   03_transform_calendar.sql — BLOQUE 3B: CARGAR FACT_CALENDAR
   ---------------------------------------------------------
   Objetivo:
     - Cargar fact_calendar desde la tabla deduplicada.
     - Garantizar unicidad por (listing_key, date).
   Fuente:
     - cur_calendar_dedup  ✔
     - dim_listing         ✔
   ========================================================= */

-- Vaciar por si hubo intentos previos
TRUNCATE TABLE fact_calendar;

-- Insertar desde la dedup + key de la dimensión
INSERT INTO fact_calendar (
  listing_key, date, is_available,
  price_clean, adjusted_price_clean,
  minimum_nights, maximum_nights
)
SELECT
  d.listing_key,
  c.date,
  c.is_available,
  c.price_clean,
  c.adjusted_price_clean,
  c.minimum_nights,
  c.maximum_nights
FROM cur_calendar_dedup AS c
JOIN dim_listing      AS d
  ON d.listing_id = c.listing_id;
  
  -- Cap a 1125 (y limpia 99999)
UPDATE fact_calendar
SET maximum_nights = 1125
WHERE maximum_nights > 1125;

-- Chequeo rápido
SELECT 
  MIN(maximum_nights) AS min_max,
  MAX(maximum_nights) AS max_max
FROM fact_calendar;

-- Solo corrige donde el máximo quedó menor al mínimo
UPDATE fact_calendar
SET maximum_nights = minimum_nights
WHERE maximum_nights < minimum_nights;

-- Verificación
SELECT COUNT(*) AS max_menor_que_min
FROM fact_calendar
WHERE maximum_nights < minimum_nights;

/* =========================================================
   BLOQUE 3B — QA RÁPIDO (fact_calendar)
   ---------------------------------------------------------
   Esperado:
     - filas_fact ≈ 8,661,286 (igual a filas_despues de la dedup)
     - filas_distintas = filas_fact
     - precios sin negativos (ya capeados)
   ========================================================= */

-- A) Conteo
SELECT COUNT(*) AS filas_fact FROM fact_calendar;

-- B) Unicidad por clave
SELECT COUNT(DISTINCT listing_key, date) AS filas_distintas FROM fact_calendar;

-- C) Stats de precios
SELECT
  SUM(price_clean IS NULL)          AS n_price_null,
  MIN(price_clean)                  AS min_price,
  MAX(price_clean)                  AS max_price,
  SUM(adjusted_price_clean IS NULL) AS n_adj_price_null,
  MIN(adjusted_price_clean)         AS min_adj_price,
  MAX(adjusted_price_clean)         AS max_adj_price
FROM fact_calendar;

/* =========================================================
   03_transform_calendar.sql — BLOQUE 4: ÍNDICES Y OPTIMIZACIÓN
   ---------------------------------------------------------
   Objetivo:
     - Agregar índices para acelerar filtros típicos en PBI.
   Decisiones:
     - PK (listing_key, date) ya existe → cubre búsquedas por key.
     - Índice por fecha para cortes de tiempo.
     - Índice por is_available para filtros de disponibilidad.
   Salida:
     - Índices creados y verificados.
   ========================================================= */

-- 1) Índices (si ya existen, MySQL los ignora con el mismo nombre)
CREATE INDEX idx_fact_calendar_date       ON fact_calendar (date);
CREATE INDEX idx_fact_calendar_available  ON fact_calendar (is_available);

-- 2) Verificación de índices
SHOW INDEX FROM fact_calendar;

-- 3) (Opcional) Ver que el optimizador los use
EXPLAIN SELECT COUNT(*)
FROM fact_calendar
WHERE date BETWEEN '2020-05-01' AND '2020-05-31'
  AND is_available = 1;


