  # =============================================================================
  # 01_preparacion.R
  # Trabajo final AID - ¿Las obras de construcción mueven a las ratas de NYC?
  #
  # Etapa de LIMPIEZA: lee los datos crudos (datos_crudos/), los ordena y
  # genera los objetos que usa index.qmd (datos_procesados/):
  #
  #   ratas.rds            un registro por avistaje (fecha, lugar, ZIP, coords)
  #   obras.rds            demoliciones (DM) y obras nuevas (NB), una fila por
  #                        trabajo, con coordenadas (para los mapas)
  #   panel_zip_mes.rds    conteos por ZIP y mes, grilla completa con ceros
  #   zonas.rds            zonas postales (MODZCTA) con polígonos, población,
  #                        totales y tasas cada 10.000 habitantes (objeto sf)
  #   resumen_calidad.rds  métricas de la limpieza (para el informe)
  #
  # La primera vez descarga de NYC Open Data los límites de las zonas postales
  # (datos_crudos/modzcta.geojson); después usa la copia local.
  #
  # Uso: con el working directory en la raíz del repositorio,
  #        source("scripts/01_preparacion.R")
  # Tarda alrededor de un minuto (los permisos son 1,3 millones de filas).
  #
  # Paquetes: tidyverse (readr, dplyr, tidyr, stringr, lubridate), sf
  # =============================================================================
  
  library(tidyverse)  # incluye lubridate desde tidyverse 2.0
  library(sf)         # datos geográficos (polígonos de las zonas postales)
  
  # -----------------------------------------------------------------------------
  # Parámetros
  # -----------------------------------------------------------------------------
  
  archivo_permisos <- "datos_crudos/DOB_Permit_Issuance_2010_2017.csv.gz"
  archivo_ratas    <- "datos_crudos/Rat_Sightings.csv.gz"
  archivo_modzcta  <- "datos_crudos/modzcta.geojson"
  
  # Zonas postales de NYC con población estimada (NYC Open Data, id pri4-ifjk)
  url_modzcta <- "https://data.cityofnewyork.us/resource/pri4-ifjk.geojson?$limit=500"
  
  # Período común: los avistajes terminan el 16/09/2017, así que el último mes
  # completo para ambos conjuntos es agosto de 2017.
  fecha_inicio <- as.Date("2010-01-01")
  fecha_fin    <- as.Date("2017-08-31")
  
  # Rectángulo que contiene a los cinco distritos (boroughs). Las coordenadas
  # fuera de él se consideran errores de geocodificación.
  lat_nyc <- c(40.49, 40.92)
  lon_nyc <- c(-74.27, -73.68)
  
  # Tipos de trabajo (job_type) que se cuentan en el panel:
  #   DM = demolición, NB = obra nueva, A1/A2/A3 = reformas (de mayor a menor)
  tipos_trabajo <- c("DM", "NB", "A1", "A2", "A3")
  
  dir.create("datos_procesados", showWarnings = FALSE)
  
  # -----------------------------------------------------------------------------
  # Funciones auxiliares
  # -----------------------------------------------------------------------------
  
  #' Normaliza un código postal a 5 dígitos.
  #'
  #' Se queda con los primeros 5 caracteres (descarta extensiones como
  #' "10001-1234") y devuelve NA si no es un ZIP de NYC: los de la ciudad
  #' empiezan con 100 a 104 y 110 a 116.
  #'
  #' @param x Vector character con códigos postales crudos.
  #' @return Vector character con el ZIP de 5 dígitos, o NA.
  normalizar_zip <- function(x) {
    zip <- str_sub(str_trim(x), 1, 5)
    if_else(str_detect(zip, "^1(0[0-4]|1[0-6])[0-9]{2}$"), zip, NA_character_)
  }
  
  #' Indica si un par de coordenadas cae dentro de NYC.
  #'
  #' @param lat,lon Vectores numéricos de latitud y longitud.
  #' @return Vector lógico (TRUE si el punto es válido).
  coordenada_valida <- function(lat, lon) {
    !is.na(lat) & !is.na(lon) &
      between(lat, lat_nyc[1], lat_nyc[2]) &
      between(lon, lon_nyc[1], lon_nyc[2])
  }
  
  # Las métricas de calidad se van guardando en esta lista.
  calidad <- list()
  
  # -----------------------------------------------------------------------------
  # 1. Avistajes de ratas (311)
  # -----------------------------------------------------------------------------
  
  message("Leyendo avistajes de ratas...")
  
  # Se lee todo como texto para controlar las conversiones de tipo.
  ratas_crudo <- read_csv(archivo_ratas,
                          col_types = cols(.default = col_character()))
  calidad$ratas_crudas <- nrow(ratas_crudo)
  calidad$ratas_columnas <- ncol(ratas_crudo)
  
  ratas <- ratas_crudo |>
    # Selección de columnas útiles, con nombres cortos en castellano
    select(
      id         = `Unique Key`,
      creado     = `Created Date`,
      cerrado    = `Closed Date`,
      tipo_lugar = `Location Type`,
      zip        = `Incident Zip`,
      borough    = Borough,
      estado     = Status,
      lat        = Latitude,
      lon        = Longitude
    ) |>
    mutate(
      # Las fechas vienen como "09/04/2015 12:00:00 AM"
      fecha       = as.Date(mdy_hms(creado, quiet = TRUE)),
      cerrado     = as.Date(mdy_hms(cerrado, quiet = TRUE)),
      dias_cierre = as.integer(cerrado - fecha),
      zip         = normalizar_zip(zip),
      borough     = na_if(borough, "Unspecified"),
      tipo_lugar  = na_if(tipo_lugar, ""),
      lat         = as.numeric(lat),
      lon         = as.numeric(lon),
      coord_ok    = coordenada_valida(lat, lon),
      lat         = if_else(coord_ok, lat, NA_real_),
      lon         = if_else(coord_ok, lon, NA_real_)
    )
  rm(ratas_crudo)
  
  calidad$ratas_fecha_na   <- sum(is.na(ratas$fecha))
  calidad$ratas_zip_na     <- sum(is.na(ratas$zip))
  calidad$ratas_borough_na <- sum(is.na(ratas$borough))
  calidad$ratas_coord_na   <- sum(!ratas$coord_ok)
  calidad$ratas_duplicadas <- sum(duplicated(ratas$id))
  
  ratas <- ratas |>
    filter(between(fecha, fecha_inicio, fecha_fin)) |>
    mutate(
      mes        = floor_date(fecha, "month"),
      anio       = year(fecha),
      mes_num    = month(fecha),
      dia_semana = wday(fecha, label = TRUE, abbr = FALSE, week_start = 1,
                        locale = "C")
    ) |>
    select(-creado, -coord_ok)
  
  calidad$ratas_finales <- nrow(ratas)
  
  # -----------------------------------------------------------------------------
  # 2. Permisos de obra (DOB)
  # -----------------------------------------------------------------------------
  
  message("Leyendo permisos de obra (1,3 millones de filas)...")
  
  # El archivo de permisos comprimido pesa 71 MB, más de lo que GitHub admite
  # sin advertencias, así que en el repositorio está partido en pedazos de
  # 15 MB (DOB_...csv.gz.0.part, .1.part, ...). Si el .gz completo no existe,
  # se reconstruye uniendo las partes en orden, byte a byte.
  if (!file.exists(archivo_permisos)) {
    partes <- sort(list.files("datos_crudos",
                              pattern = "^DOB_Permit_Issuance_2010_2017\\.csv\\.gz\\.[0-9]+\\.part$",
                              full.names = TRUE))
    stopifnot("Faltan las partes del archivo de permisos en datos_crudos/" =
                length(partes) > 0)
    salida <- file(archivo_permisos, open = "wb")
    for (parte in partes) {
      writeBin(readBin(parte, what = "raw", n = file.size(parte)), salida)
    }
    close(salida)
  }
  
  permisos_crudo <- read_csv(archivo_permisos,
                             col_types = cols(.default = col_character()))
  calidad$permisos_crudos <- nrow(permisos_crudo)
  calidad$permisos_columnas <- ncol(permisos_crudo)
  
  permisos <- permisos_crudo |>
    select(
      job         = job__,
      borough,
      zip         = zip_code,
      job_type,
      permit_type,
      residencial = residential,
      estado      = permit_status,
      emitido     = issuance_date,
      nta         = gis_nta_name,
      lat         = gis_latitude,
      lon         = gis_longitude
    ) |>
    mutate(
      # Fechas con dos formatos mezclados: "06/17/2015" y "2015-06-17"
      fecha = as.Date(parse_date_time(emitido, orders = c("mdY", "Ymd"),
                                      quiet = TRUE)),
      # "residential" vale "YES" o vacío. A diferencia del notebook de
      # referencia, NO se asume que vacío = no residencial: queda como NA.
      residencial = if_else(residencial == "YES", TRUE, NA),
      zip         = normalizar_zip(zip),
      lat         = as.numeric(lat),
      lon         = as.numeric(lon),
      coord_ok    = coordenada_valida(lat, lon),
      lat         = if_else(coord_ok, lat, NA_real_),
      lon         = if_else(coord_ok, lon, NA_real_)
    )
  rm(permisos_crudo)
  
  calidad$permisos_fecha_na <- sum(is.na(permisos$fecha))
  calidad$permisos_zip_na   <- sum(is.na(permisos$zip))
  calidad$permisos_coord_na <- sum(!permisos$coord_ok)
  
  permisos <- permisos |>
    filter(between(fecha, fecha_inicio, fecha_fin)) |>
    mutate(mes = floor_date(fecha, "month")) |>
    select(-emitido, -coord_ok)
  
  calidad$permisos_finales <- nrow(permisos)
  
  # Un mismo trabajo (job) tiene varios permisos: secuencias, tipos de permiso,
  # renovaciones. Para medir "obras" se cuenta cada trabajo una sola vez, en el
  # mes de su primer permiso, que es cuando la obra arranca.
  trabajos <- permisos |>
    arrange(fecha) |>
    distinct(job, .keep_all = TRUE)
  
  calidad$trabajos <- nrow(trabajos)
  calidad$trabajos_por_tipo <- count(trabajos, job_type, sort = TRUE)
  
  # Obras "pesadas" con coordenadas, para los mapas.
  obras <- trabajos |>
    filter(job_type %in% c("DM", "NB"), !is.na(lat))
  
  # -----------------------------------------------------------------------------
  # 3. Panel ZIP x mes
  # -----------------------------------------------------------------------------
  
  message("Armando el panel ZIP x mes...")
  
  conteo_ratas <- ratas |>
    filter(!is.na(zip)) |>
    count(zip, mes, name = "ratas")
  
  conteo_permisos <- permisos |>
    filter(!is.na(zip)) |>
    count(zip, mes, name = "permisos")
  
  # Trabajos por tipo, pasados a columnas: obras_DM, obras_NB, ...
  conteo_obras <- trabajos |>
    filter(!is.na(zip), job_type %in% tipos_trabajo) |>
    count(zip, mes, job_type) |>
    pivot_wider(names_from = job_type, values_from = n,
                names_prefix = "obras_", values_fill = 0)
  
  # Grilla completa (todos los ZIP x todos los meses): los meses sin eventos
  # valen 0 en lugar de faltar, algo necesario para series y rezagos.
  meses <- seq(fecha_inicio, floor_date(fecha_fin, "month"), by = "month")
  zips  <- sort(union(conteo_ratas$zip, conteo_permisos$zip))
  
  # Distrito de cada ZIP: el más frecuente entre avistajes y permisos.
  borough_zip <- bind_rows(
    select(ratas, zip, borough),
    select(permisos, zip, borough)
  ) |>
    filter(!is.na(zip), !is.na(borough)) |>
    mutate(borough = str_to_title(borough)) |>
    count(zip, borough) |>
    slice_max(n, n = 1, by = zip, with_ties = FALSE) |>
    select(-n)
  
  panel <- expand_grid(zip = zips, mes = meses) |>
    left_join(conteo_ratas, by = c("zip", "mes")) |>
    left_join(conteo_permisos, by = c("zip", "mes")) |>
    left_join(conteo_obras, by = c("zip", "mes")) |>
    mutate(across(c(ratas, permisos, starts_with("obras_")),
                  \(x) replace_na(x, 0L))) |>
    left_join(borough_zip, by = "zip") |>
    # Rezagos de 1 a 3 meses de demoliciones y obras nuevas, dentro de cada ZIP
    arrange(zip, mes) |>
    group_by(zip) |>
    mutate(
      across(c(obras_DM, obras_NB),
             list(lag1 = \(x) lag(x, 1), lag2 = \(x) lag(x, 2),
                  lag3 = \(x) lag(x, 3)))
    ) |>
    ungroup() |>
    mutate(anio = year(mes), mes_num = month(mes))
  
  calidad$panel_zips  <- length(zips)
  calidad$panel_meses <- length(meses)
  calidad$periodo     <- c(fecha_inicio, fecha_fin)
  
  # -----------------------------------------------------------------------------
  # 4. Zonas postales con población (MODZCTA) para normalizar y mapear
  # -----------------------------------------------------------------------------
  
  # MODZCTA (Modified ZIP Code Tabulation Areas, NYC DOHMH) agrupa los ZIP en
  # 178 zonas con límites geográficos y población estimada (pop_est). Se lee
  # desde NYC Open Data la primera vez y se guarda en datos_crudos/.
  message("Preparando zonas postales (MODZCTA)...")
  
  if (!file.exists(archivo_modzcta)) {
    download.file(url_modzcta, archivo_modzcta, mode = "wb", quiet = TRUE)
  }
  
  modzcta <- read_sf(archivo_modzcta) |>
    transmute(
      modzcta,
      poblacion = as.numeric(pop_est),
      zcta
    )
  
  # Equivalencia ZIP -> zona: la columna zcta lista los ZIP de cada zona
  # separados por coma (por ejemplo "10001, 10119, 10199").
  zip_zona <- modzcta |>
    st_drop_geometry() |>
    separate_longer_delim(zcta, delim = ",") |>
    transmute(zip = str_trim(zcta), modzcta) |>
    distinct(zip, .keep_all = TRUE)
  
  # Totales del período por zona y tasas cada 10.000 habitantes.
  totales_zona <- panel |>
    inner_join(zip_zona, by = "zip") |>
    group_by(modzcta) |>
    summarise(
      borough      = first(borough),
      ratas        = sum(ratas),
      demoliciones = sum(obras_DM),
      obras_nuevas = sum(obras_NB),
      .groups = "drop"
    )
  
  zonas <- modzcta |>
    select(-zcta) |>
    left_join(totales_zona, by = "modzcta") |>
    mutate(
      across(c(ratas, demoliciones, obras_nuevas), \(x) replace_na(x, 0L)),
      # Zonas sin población (parques, aeropuertos) quedan con tasa NA
      poblacion = na_if(poblacion, 0),
      tasa_ratas        = 1e4 * ratas / poblacion,
      tasa_demoliciones = 1e4 * demoliciones / poblacion,
      tasa_obras_nuevas = 1e4 * obras_nuevas / poblacion
    )
  
  calidad$zonas          <- nrow(zonas)
  calidad$ratas_sin_zona <- sum(panel$ratas) - sum(zonas$ratas)
  
  # -----------------------------------------------------------------------------
  # 5. Guardado
  # -----------------------------------------------------------------------------
  
  write_rds(ratas,   "datos_procesados/ratas.rds", compress = "xz")
  write_rds(obras,   "datos_procesados/obras.rds", compress = "xz")
  write_rds(panel,   "datos_procesados/panel_zip_mes.rds", compress = "xz")
  write_rds(zonas,   "datos_procesados/zonas.rds", compress = "xz")
  write_rds(calidad, "datos_procesados/resumen_calidad.rds")
  
  message("Listo: ", nrow(ratas), " avistajes, ", nrow(obras),
          " obras DM/NB, panel de ", nrow(panel), " filas.")
