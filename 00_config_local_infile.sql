-- A) Habilitar la carga local en el servidor (persiste tras reinicio)
SET PERSIST local_infile = 1;

-- B) Verificar que quedó habilitado (debe decir 1)
SHOW VARIABLES LIKE 'local_infile';

-- C) (Solo informar) Carpeta segura para INFILE sin LOCAL
--    Si ves una ruta aquí, podés usar LOAD DATA INFILE (sin LOCAL)
--    moviendo los CSV a esa carpeta. Si aparece NULL, ignoralo.
SHOW VARIABLES LIKE 'secure_file_priv';
