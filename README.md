# Trabajo final — Análisis Inteligente de Datos (Universidad Austral)

**¿Las obras de construcción mueven a las ratas de Nueva York?**
Permisos de obra y avistajes de ratas en NYC, 2010-2017.

Autor: Leandro Esteban Cepeda

## Estructura

```
├── index.qmd                 informe (Quarto → index.html)
├── index.html                informe renderizado (GitHub Pages)
├── scripts/
│   └── 01_preparacion.R      limpieza: datos_crudos → datos_procesados
├── datos_crudos/             datos originales comprimidos + README con fuentes
└── datos_procesados/         objetos .rds que lee el informe
```

## Cómo reproducirlo

Con el working directory en la raíz del repositorio (abrir `trabajo-final.Rproj`):

1. `source("scripts/01_preparacion.R")` regenera `datos_procesados/` (~30 s).
   No es obligatorio: `index.qmd` lo ejecuta solo si faltan los `.rds`.
2. Renderizar `index.qmd` (botón *Render* o `quarto render index.qmd`).

Paquetes: `tidyverse`, `sf`, `plotly`, `leaflet`, `leaflet.extras`, `htmltools`, `DT`, `hexbin`.

La primera ejecución de `01_preparacion.R` descarga de NYC Open Data los límites
de las zonas postales (`datos_crudos/modzcta.geojson`, MODZCTA) y genera
`datos_procesados/zonas.rds`. Hace falta conexión a internet esa única vez.

## Fuentes de datos

Ver `datos_crudos/README.md`.
