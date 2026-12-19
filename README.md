# Monitor macrofinanciero del Perú: riesgo de crédito

Dashboard en Power BI que cruza 13 series del BCRP (inflación, tasa de referencia, tipo de cambio, crédito y morosidad) para responder una pregunta de riesgo: **¿el entorno macro está preparando un aumento de la morosidad?**

**Stack:** Python (descarga vía API) · Google BigQuery (SQL) · Power BI (DAX, `.pbip`)
**Periodo:** ene-2015 a nov-2026 (morosidad por entidad desde 2018)

![Resumen](img/capturas/01_resumen.png)

## Hallazgos principales

1. **El BCRP vuelve a quedar detrás de la inflación.** La inflación pasó de 2.21% (feb-26) a 6.27% (nov-26) con la tasa de referencia fija en 4.25%. La tasa real es negativa desde ago-26 (-1.00% en oct-26). En 2021-2022 llegó a -4.45% y no volvió a ser positiva hasta jun-23.
2. **El choque de oferta ya contagia a la subyacente.** La inflación subyacente subió de 2.13% a 3.32% en 2026 y superó el techo de la meta (3%) en oct-26.
3. **Riesgo de descalce cambiario bajo.** El dólar está en S/ 3.44 (máximo S/ 4.11 en sep-21) y la depreciación anual es 2.03%.
4. **El ciclo de crédito se calienta.** El crédito de consumo crece 13.81% anual mientras la morosidad del sistema está en 2.75%, su mínimo desde 2018. En el ciclo anterior, la morosidad tocó su máximo (4.57%, may-24) unos **20 meses después** del pico del crédito (23.98%, sep-22).

**Conclusión:** tasa real negativa, subyacente sobre la meta y consumo acelerándose es la combinación que precedió el alza de morosidad de 2023-2024. Si el patrón se repite, la morosidad del sistema podría subir hacia fines de 2027. Detalle en [docs/conclusiones.md](docs/conclusiones.md).

## Páginas del dashboard

| Página | Pregunta que responde |
| --- | --- |
| Resumen | ¿Aprieta o afloja el BCRP? ¿Se deteriora la cartera? |
| Política monetaria | ¿Frena o impulsa la economía la tasa real? ¿Choque temporal o inflación de fondo? |
| Tipo de cambio | ¿Qué tan caro está el dólar? ¿Se deprecia el sol? |
| Crédito y morosidad | ¿Qué segmento crece más rápido? ¿Dónde se concentra la morosidad? |

<details>
<summary>Ver las otras páginas</summary>

![Política monetaria](img/capturas/02_politica_monetaria.png)
![Tipo de cambio](img/capturas/03_tipo_cambio.png)
![Crédito y morosidad](img/capturas/04_credito_morosidad.png)

</details>

## Flujo de datos

```
BCRPData (API) → Python → CSV (data/raw) → BigQuery: bcrp_raw.series
   → 01_pivot.sql → 02_variaciones.sql → bcrp_analytics.fact_macro_mensual
   → 03_controles.sql (7 controles de calidad) → Power BI (Import)
```

| Carpeta | Contenido |
| --- | --- |
| `python/` | `descargar_bcrp.py` descarga las 13 series de la API del BCRP; `descargar_y_cargar_bcrp.ipynb` (Colab) además las carga a BigQuery |
| `data/raw/` | Un CSV por serie generado por el script (`fecha, valor, codigo`) y `bcrp_series_largo.csv` (las 13 series juntas, 1.849 filas, la tabla que se carga en BigQuery) |
| `sql/` | Pivot a formato ancho, variables derivadas y controles de calidad |
| `powerbi/` | Proyecto Power BI (`.pbip`): modelo, medidas DAX y reporte en texto |
| `img/` | Capturas del dashboard e íconos propios |
| `docs/` | Conclusiones completas y el dashboard en PDF |

## Series utilizadas

| Columna | Código BCRP | Descripción |
| --- | --- | --- |
| `inflacion` | PN01273PM | IPC Lima, variación % 12 meses |
| `inflacion_subyacente` | PN01279PM | IPC subyacente, variación % 12 meses |
| `tasa_referencia` | PD04722MM | Tasa de referencia del BCRP (%) |
| `tipo_cambio` | PN01206PM | Tipo de cambio interbancario venta, promedio (S/ por US$) |
| `credito_var` | PN00539MM | Crédito al sector privado, crecimiento anual (%) |
| `credito_saldo` | PN00535MM | Crédito al sector privado, saldo (millones S/) |
| `credito_empresas` | PN00536MM | Crédito a empresas, crecimiento anual (%) |
| `credito_consumo` | PN00537MM | Crédito de consumo, crecimiento anual (%) |
| `credito_hipotecario` | PN00538MM | Crédito hipotecario, crecimiento anual (%) |
| `morosidad` | PN07746EM | Morosidad de las empresas bancarias (%) |
| `morosidad_falabella` | PN07739EM | Morosidad Banco Falabella (%) |
| `morosidad_ripley` | PN07741EM | Morosidad Banco Ripley (%) |
| `morosidad_mibanco` | PN07737EM | Morosidad Mibanco (%) |

## Decisiones de modelado

- **Tasa real** = tasa de referencia − inflación anual (ex post).
- **Semáforos** calculados en SQL, no en Power BI, para que la regla quede documentada en un solo lugar:
  - Inflación: verde 1–3%, ámbar 3–4%, rojo fuera del rango.
  - Postura monetaria: expansiva (tasa real < 0), neutral (0–2), contractiva (> 2).
  - Tipo de cambio: solo la **depreciación** es riesgo (deudores en dólares con ingresos en soles); verde ≤ 2.5%, ámbar ≤ 5%, rojo > 5%.
  - Morosidad: según su variación en 12 meses; verde ≤ 0 pp, ámbar ≤ 0.3 pp, rojo > 0.3 pp.
- **Morosidad desde 2018:** entre 2015 y 2017 la serie del BCRP es negativa y salta a ~3% en ene-2018 (cambio de definición), además de repetir meses idénticos de un año a otro (controles 2 y 3). Por eso se usa solo desde ene-2018.
- **Las tarjetas muestran el último dato disponible** de cada serie (`LASTNONBLANKVALUE`). Por eso la tasa real usa oct-26 (último mes con tasa de referencia) y la inflación usa nov-26.
- La morosidad debe leerse junto con castigos y reprogramaciones, que pueden bajarla sin que el riesgo baje (por ejemplo, Ripley en 2021).

## Controles de calidad (`03_controles.sql`)

Cada control se ejecuta por separado y su resultado se revisa antes de construir el dashboard:

1. **Completitud de la carga:** 13 series, 143 o 142 meses según la serie, 0 nulos (1.849 filas).
2. **Morosidad negativa:** valores imposibles, solo antes de 2018 (motiva el corte).
3. **Valores repetidos de un año a otro:** detecta copias como feb-15 = feb-16 en la morosidad.
4. **Saltos bruscos en el crédito** (> 3 pp en un mes): solo mar-18 y mar-19, datos puntuales.
5. **Validación cruzada:** el crecimiento del crédito calculado con el saldo coincide con la serie oficial del BCRP.
6. **Continuidad del calendario:** ningún mes faltante, para que `LAG(x, 12)` compare contra el mes correcto.
7. **Semáforos por año:** revisión de que las reglas tengan sentido (p. ej. tipo de cambio en rojo en 2021).

## Cómo reproducirlo

1. Desde la carpeta del proyecto: `pip install requests pandas` y `python python/descargar_bcrp.py` (o el notebook en Google Colab). Genera `data/raw/bcrp_series_largo.csv` (ya incluido en el repositorio, por si quieres saltarte este paso).
2. Crear un proyecto en BigQuery (sandbox gratuito), cargar `bcrp_series_largo.csv` como tabla `bcrp_raw.series` y ejecutar los scripts de `sql/` en orden.
3. Abrir `powerbi/dashboard_macro.pbip` en Power BI Desktop y cambiar el origen a tu proyecto de BigQuery.

> En el sandbox de BigQuery las tablas expiran a los 60 días: si el dashboard no actualiza, vuelve a correr los pasos 1 y 2.

## Autor

Carlos Manuel · [LinkedIn](https://www.linkedin.com/in/carlosmanuelq)
Fuente de datos: [BCRPData](https://estadisticas.bcrp.gob.pe/estadisticas/series/)
