/* =================================================
ETAPA 2 — Limpieza y Transformación (Tablas Finales)
BLOQUE 1: DIM_LISTINGS
Proyecto: Airbnb BA
Dependencias: 01_airbnb_creacion_y_carga_staging.sql

Objetivo:
- Partir de stg_listings y construir dim_listings (PK listing_id).
- Corregir tipos, limpiar textos y deduplicar por id.
- Completar flags dq_host_null y dq_neigh_null.
Controles:
- Conteos, nulos, duplicados, referencial calendar→listings.
===================================================== */

USE airbnb_sql;

-- D1.1 Conteo total
SELECT COUNT(*) AS filas_stg_listings
FROM stg_listings;

-- D1.2 Nulos en campos clave
SELECT
  SUM(id IS NULL)                      AS nulos_id,
  SUM(host_id IS NULL)                 AS nulos_host_id,
  SUM(name IS NULL)                    AS nulos_name,
  SUM(neighbourhood_cleansed IS NULL)  AS nulos_neigh,
  SUM(price IS NULL)                   AS nulos_price
FROM stg_listings;

-- D1.3 Duplicados por id (conteo + ejemplos)
SELECT COUNT(*) AS total_filas, COUNT(DISTINCT id) AS ids_unicos
FROM stg_listings;

SELECT id, COUNT(*) AS repeticiones
FROM stg_listings
GROUP BY id
HAVING COUNT(*) > 1
ORDER BY repeticiones DESC
LIMIT 10;
