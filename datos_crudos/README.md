# datos_crudos — fuentes de los datos

Archivos originales, **sin modificar**, comprimidos con gzip para respetar el
límite de tamaño de GitHub (`readr::read_csv()` los lee directamente).
Toda la limpieza se hace en `scripts/01_preparacion.R`.

## Rat_Sightings.csv.gz

- Fuente: Kaggle, *NYC Rat Sightings* (City of New York, portal 311)
  <https://www.kaggle.com/datasets/new-york-city/nyc-rat-sightings>
- Cobertura: 2010-01-01 a 2017-09-16, ~102.000 registros, 52 columnas
- Licencia: CC0 (dominio público)
- Es el mismo archivo que usa el notebook de referencia:
  <https://www.kaggle.com/code/sazack/nyc-building-permits-will-you-encounter-rats>

## DOB_Permit_Issuance_2010_2017.csv.gz (en 5 partes)

> Por el límite de tamaño de GitHub, este archivo (71 MB) está partido en
> `DOB_Permit_Issuance_2010_2017.csv.gz.0.part` a `.4.part` (15 MB cada una).
> `scripts/01_preparacion.R` las une automáticamente si falta el `.gz`.


- Fuente: NYC Open Data, *DOB Permit Issuance* (id `ipu4-2q9a`)
  <https://data.cityofnewyork.us/Housing-Development/DOB-Permit-Issuance/ipu4-2q9a>
  (el dataset que usa el notebook figura como privado en Kaggle; este es su origen)
- Descargado el 2026-11-23 vía API SODA, en páginas de 50.000 filas ordenadas por `:id`
- Filtro de filas: `issuance_date` de 2010 a 2017 (~1,34 millones de registros),
  para coincidir con el período de los avistajes
- Columnas: se excluyeron los datos personales (nombres, teléfonos, n.º de licencia
  y domicilio del permisionario y del propietario, y razón social). Se conservan
  35 columnas: ubicación (borough, BIN, dirección de la obra, block, lot, ZIP,
  community board, lat/long, council district, census tract, NTA), tipo de trabajo
  y de permiso, estado, fechas, y tipo de propietario
- Ojo: `issuance_date` y el resto de las fechas vienen como texto con formatos
  mezclados (`MM/DD/YYYY` y `YYYY-MM-DD`). Hay que parsearlas con
  `lubridate::parse_date_time(x, orders = c("mdY", "Ymd"))`
- Consulta usada (API SODA, CSV, paginada con `$limit=50000&$offset=...`):
  `https://data.cityofnewyork.us/resource/ipu4-2q9a.csv?$select=<35 columnas>&$where=issuance_date like '%2010%' or ... or issuance_date like '%2017%'&$order=:id`

## Validación (2026-11-23)

| | Permisos | Ratas |
|---|---|---|
| Filas | 1.339.988 | 101.914 |
| Columnas | 35 | 52 |
| Período | 2010-01-02 a 2017-12-31 | 2010-01-01 a 2017-09-16 |
| Fechas no parseables | 0 | 0 |
| Sin coordenadas | 2.752 | 706 |
| Duplicados exactos | 0 | — |

Permisos por `job_type`: A2 853.136 · A3 178.655 · NB 136.727 · A1 119.988 · SG 26.585 · DM 24.897.

## modzcta.geojson

- Fuente: NYC Department of Health (DOHMH), *Modified Zip Code Tabulation Areas
  (MODZCTA)*, NYC Open Data (id `pri4-ifjk`)
  <https://data.cityofnewyork.us/Health/Modified-Zip-Code-Tabulation-Areas-MODZCTA-/pri4-ifjk>
- 178 zonas postales con polígonos, población estimada (`pop_est`) y la lista de
  ZIP que agrupa cada una (`zcta`)
- Lo descarga `scripts/01_preparacion.R` la primera vez que se ejecuta
