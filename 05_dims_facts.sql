/* =========================================================
   05_dims_facts.sql — BLOQUE 1: DIM_DATE (calendario)
   ---------------------------------------------------------
   Objetivo:
     - Crear la dimensión de fechas para PBI.
     - Rango: MIN(date)..MAX(date) de fact_calendar.
     - Clave natural: date; clave surrogate opcional date_key (YYYYMMDD).
   Fuente:
     - fact_calendar  ✔
   Salida:
     - dim_date (una fila por día)
   ========================================================= */

DROP TABLE IF EXISTS dim_date;

-- 1) Tomamos el rango real del modelo
SET @dmin := (SELECT MIN(date) FROM fact_calendar);
SET @dmax := (SELECT MAX(date) FROM fact_calendar);

-- 2) Generamos todas las fechas del rango con CTE recursivo
CREATE TABLE dim_date AS
WITH RECURSIVE d AS (
  SELECT @dmin AS dt
  UNION ALL
  SELECT DATE_ADD(dt, INTERVAL 1 DAY) FROM d WHERE dt < @dmax
)
SELECT
  dt                                     AS date,
  CAST(DATE_FORMAT(dt,'%Y%m%d') AS INT)  AS date_key,
  YEAR(dt)                               AS year,
  QUARTER(dt)                            AS quarter,
  MONTH(dt)                              AS month_num,
  DATE_FORMAT(dt,'%b')                   AS month_abbr,
  DATE_FORMAT(dt,'%M')                   AS month_name,
  WEEK(dt, 3)                            AS iso_week,      -- modo ISO
  DAY(dt)                                AS day_of_month,
  DATE_FORMAT(dt,'%a')                   AS weekday_abbr,
  DATE_FORMAT(dt,'%W')                   AS weekday_name,
  CASE WHEN DAYOFWEEK(dt) IN (1,7) THEN 1 ELSE 0 END AS is_weekend
FROM d
ORDER BY dt;

-- 3) Índices/PK
ALTER TABLE dim_date
  ADD CONSTRAINT pk_dim_date PRIMARY KEY (date),
  ADD UNIQUE KEY uk_dim_date_key (date_key);

/* --- Versión anterior: NO USAR ---
CREATE TABLE dim_date AS
WITH RECURSIVE ...
... (contenido viejo)
*/

/* =========================================================
   05_dims_facts.sql — BLOQUE 1 (fix): DIM_DATE con CTE
   --------------------------------------------------------- */

DROP TABLE IF EXISTS dim_date;

-- Rango real tomado de la fact
SET @dmin := (SELECT MIN(date) FROM fact_calendar);
SET @dmax := (SELECT MAX(date) FROM fact_calendar);

-- OJO: sin "AS" entre el nombre de tabla y el WITH
CREATE TABLE dim_date
WITH RECURSIVE d AS (
  SELECT @dmin AS dt
  UNION ALL
  SELECT DATE_ADD(dt, INTERVAL 1 DAY) FROM d WHERE dt < @dmax
)
SELECT
  dt                                     AS date,
  CAST(DATE_FORMAT(dt,'%Y%m%d') AS unsigned)  AS date_key,
  YEAR(dt)                               AS year,
  QUARTER(dt)                            AS quarter,
  MONTH(dt)                              AS month_num,
  DATE_FORMAT(dt,'%b')                   AS month_abbr,
  DATE_FORMAT(dt,'%M')                   AS month_name,
  WEEK(dt, 3)                            AS iso_week,      -- ISO
  DAY(dt)                                AS day_of_month,
  DATE_FORMAT(dt,'%a')                   AS weekday_abbr,
  DATE_FORMAT(dt,'%W')                   AS weekday_name,
  CASE WHEN DAYOFWEEK(dt) IN (1,7) THEN 1 ELSE 0 END AS is_weekend
FROM d
ORDER BY dt;

ALTER TABLE dim_date
  ADD CONSTRAINT pk_dim_date PRIMARY KEY (date),
  ADD UNIQUE KEY uk_dim_date_key (date_key);

/* 05_dims_facts.sql — BLOQUE 1bis: FIX TIPOS + PK/UK en dim_date */
ALTER TABLE dim_date
  MODIFY COLUMN `date` DATE NOT NULL,
  MODIFY COLUMN `date_key` INT NOT NULL,
  MODIFY COLUMN `month_abbr` VARCHAR(3),
  MODIFY COLUMN `month_name` VARCHAR(20),
  MODIFY COLUMN `weekday_abbr` VARCHAR(3),
  MODIFY COLUMN `weekday_name` VARCHAR(20);

ALTER TABLE dim_date
  ADD CONSTRAINT pk_dim_date PRIMARY KEY (`date`),
  ADD UNIQUE KEY uk_dim_date_key (`date_key`);

SELECT COUNT(*) AS dias_dim FROM dim_date;
SELECT MIN(`date`) AS min_date, MAX(`date`) AS max_date FROM dim_date;
SELECT DATEDIFF(MAX(`date`), MIN(`date`)) + 1 AS dias_esperados FROM dim_date;

/* =========================================================
   05_dims_facts.sql — BLOQUE 2: FK fact_calendar → dim_date
   ---------------------------------------------------------
   Objetivo:
     - Asegurar integridad entre el hecho diario y la dim de fechas.
   Precondición:
     - dim_date con PK (date) ✔
     - fact_calendar con índice en (date) ✔
   ========================================================= */

ALTER TABLE fact_calendar
  ADD CONSTRAINT fk_fact_calendar_date
    FOREIGN KEY (date)
    REFERENCES dim_date(date)
    ON UPDATE CASCADE
    ON DELETE RESTRICT;

-- Debe devolver 0
SELECT COUNT(*) AS fechas_sin_match
FROM fact_calendar fc
LEFT JOIN dim_date d ON d.date = fc.date
WHERE d.date IS NULL;

-- Ver la FK creada
SELECT CONSTRAINT_NAME, REFERENCED_TABLE_NAME
FROM information_schema.KEY_COLUMN_USAGE
WHERE TABLE_SCHEMA = DATABASE()
  AND TABLE_NAME = 'fact_calendar'
  AND REFERENCED_TABLE_NAME = 'dim_date';

