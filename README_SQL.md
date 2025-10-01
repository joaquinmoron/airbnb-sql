# Scripts SQL – Proyecto Digital House Airbnb

## Orden de ejecución
1. **00_config_local_infile.sql**  
   Habilita `LOAD DATA LOCAL INFILE` (si se usa carga masiva).

2. **01_airbnb_creacion_y_carga_staging.sql**  
   Crea tablas *staging* y carga CSV crudos.

3. **02_transform_listings.sql**  
   Limpieza y transformación de listings.

4. **02b_clean_dim_listings.sql**  
   Curación final y generación de `dim_listing`.

5. **03_transform_calendar.sql**  
   Limpieza/transformación del calendario y generación de `fact_calendar`.  
   (Incluye los fixes que antes estaban en 03b.)

6. **04_transform_reviews.sql**  
   Limpieza/transformación de reviews.

7. **05_dims_facts.sql**  
   Construye tablas finales del modelo:  
   - `dim_listing`  
   - `dim_date`  
   - `fact_calendar`  
   - `reviews_unmatched` (si aplica)

## Tablas finales (datasets limpios para Power BI)
- `dim_listing`
- `dim_date`
- `fact_calendar`
- `reviews_unmatched`

## Notas
- Ejecutar en el orden listado.  
- Revisar el esquema/base de destino antes de correr (`USE <airbnb_sql>;`).
