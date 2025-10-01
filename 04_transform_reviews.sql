/* =========================================================
   04_transform_reviews.sql — BLOQUE 1: CURADO BÁSICO
   ---------------------------------------------------------
   Objetivo:
     - Crear una tabla curada desde staging.
     - Normalizar textos y calcular largo de comentario.
   Precondición:
     - stg_reviews cargada (solapa 01) ✔
   Salida:
     - cur_reviews_tmp (aún sin deduplicar)
   ========================================================= */

DROP TABLE IF EXISTS cur_reviews_tmp;

CREATE TABLE cur_reviews_tmp AS
SELECT
  id,
  listing_id,
  date,
  reviewer_id,
  TRIM(reviewer_name)              AS reviewer_name,
  TRIM(comments)                   AS comments,
  CHAR_LENGTH(TRIM(comments))      AS comment_length
FROM stg_reviews;

/* =========================================================
   BLOQUE 1 — QA RÁPIDO (reviews curado)
   ---------------------------------------------------------
   Chequeos:
     - Conteo total y rango de fechas
     - Nulos clave
     - Duplicados por id
     - Huérfanos vs dim_listing (listing_id sin match)
   ========================================================= */

-- A) Conteo + rango de fechas
SELECT COUNT(*) AS filas_cur FROM cur_reviews_tmp;
SELECT MIN(date) AS min_date, MAX(date) AS max_date FROM cur_reviews_tmp;

-- B) Nulos clave
SELECT
  SUM(id IS NULL)         AS id_nulos,
  SUM(listing_id IS NULL) AS listing_id_nulos,
  SUM(date IS NULL)       AS date_nulos
FROM cur_reviews_tmp;

-- C) Duplicados por id (top 10)
SELECT id, COUNT(*) AS rep
FROM cur_reviews_tmp
GROUP BY id
HAVING COUNT(*) > 1
ORDER BY rep DESC
LIMIT 10;

-- D) Huérfanos vs dim_listing
SELECT COUNT(*) AS huerfanos
FROM cur_reviews_tmp r
LEFT JOIN dim_listing d
  ON d.listing_id = r.listing_id
WHERE d.listing_id IS NULL;

/* =========================================================
   04_transform_reviews.sql — BLOQUE 2: DEDUP + OVERLAP
   ---------------------------------------------------------
   Objetivo:
     - Quitar duplicados por `id` (nos quedamos con el más “informativo”).
     - Medir el solapamiento con `dim_listing` (matches vs huérfanos).
   Regla de dedup:
     - Prioridad: mayor `comment_length`, luego fecha más reciente.
   Fuente:
     - cur_reviews_tmp (BLOQUE 1) ✔
   Salida:
     - cur_reviews_dedup (1 fila por id)
     - Métricas de match/huérfanos para decidir el siguiente paso.
   ========================================================= */

DROP TABLE IF EXISTS cur_reviews_dedup;

CREATE TABLE cur_reviews_dedup AS
SELECT *
FROM (
  SELECT
    r.*,
    ROW_NUMBER() OVER (
      PARTITION BY r.id
      ORDER BY r.comment_length DESC, r.date DESC
    ) AS rn
  FROM cur_reviews_tmp r
) x
WHERE x.rn = 1;

-- =======================
-- QA DEDUP + OVERLAP
-- =======================

-- 1) Filas antes vs después de dedup
SELECT
  (SELECT COUNT(*) FROM cur_reviews_tmp)   AS filas_antes,
  (SELECT COUNT(*) FROM cur_reviews_dedup) AS filas_despues;

-- 2) ¿Cuántos ids tenían duplicados?
SELECT COUNT(*) AS ids_con_duplicados
FROM (
  SELECT id
  FROM cur_reviews_tmp
  GROUP BY id
  HAVING COUNT(*) > 1
) t;

-- 3) Solapamiento con listings (cuántas reviews matchean)
SELECT
  (SELECT COUNT(*) FROM cur_reviews_dedup r
     JOIN dim_listing d ON d.listing_id = r.listing_id) AS reviews_con_match,
  (SELECT COUNT(*) FROM cur_reviews_dedup r
     LEFT JOIN dim_listing d ON d.listing_id = r.listing_id
     WHERE d.listing_id IS NULL)                         AS reviews_huerfanas;

/* =========================================================
   04_transform_reviews.sql — BLOQUE 3: FACT_REVIEWS (final)
   ---------------------------------------------------------
   Objetivo:
     - Crear la tabla de hechos de reviews ligada a dim_listing.
     - Grano: 1 fila por review (id único).
     - Nota: Dado que no hay match, la carga quedará en 0 filas.
   Fuente:
     - cur_reviews_dedup  ✔
     - dim_listing        ✔
   Salida:
     - fact_reviews  (FK a dim_listing)
   ========================================================= */

DROP TABLE IF EXISTS fact_reviews;

CREATE TABLE fact_reviews (
  review_id        BIGINT      NOT NULL,
  listing_key      INT         NOT NULL,
  date             DATE        NOT NULL,
  reviewer_id      BIGINT      NULL,
  reviewer_name    VARCHAR(255) NULL,
  comment_length   INT         NULL,
  CONSTRAINT pk_fact_reviews PRIMARY KEY (review_id),
  CONSTRAINT fk_fact_reviews_listing
    FOREIGN KEY (listing_key) REFERENCES dim_listing(listing_key)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Carga (solo las que matchean; en este dataset serán 0 filas)
INSERT INTO fact_reviews (
  review_id, listing_key, date, reviewer_id, reviewer_name, comment_length
)
SELECT
  r.id,
  d.listing_key,
  r.date,
  r.reviewer_id,
  r.reviewer_name,
  r.comment_length
FROM cur_reviews_dedup r
JOIN dim_listing d
  ON d.listing_id = r.listing_id;

/* =========================================================
   BLOQUE 3 — QA RÁPIDO (fact_reviews)
   ---------------------------------------------------------
   Esperado en este dataset:
     - filas_fact_reviews = 0
   ========================================================= */

SELECT COUNT(*) AS filas_fact_reviews FROM fact_reviews;

/* =========================================================
   04_transform_reviews.sql — BLOQUE 3bis: REVIEWS UNMATCHED
   ---------------------------------------------------------
   Objetivo:
     - Conservar las reviews que NO matchean con dim_listing.
     - Útil para EDA y documentación (no participa del star schema).
   Fuente:
     - cur_reviews_dedup ✔
     - dim_listing ✔
   Salida:
     - reviews_unmatched
   ========================================================= */

DROP TABLE IF EXISTS reviews_unmatched;

CREATE TABLE reviews_unmatched AS
SELECT
  r.id              AS review_id,
  r.listing_id,
  r.date,
  r.reviewer_id,
  r.reviewer_name,
  r.comment_length,
  r.comments
FROM cur_reviews_dedup r
LEFT JOIN dim_listing d
  ON d.listing_id = r.listing_id
WHERE d.listing_id IS NULL;

-- QA rápido
SELECT COUNT(*) AS filas_unmatched FROM reviews_unmatched;
SELECT * FROM reviews_unmatched LIMIT 5;

