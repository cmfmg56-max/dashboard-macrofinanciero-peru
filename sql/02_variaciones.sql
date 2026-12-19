-- =============================================================================
-- 02_variaciones.sql
-- Proyecto : Dashboard macrofinanciero del Perú (BCRP → BigQuery → Power BI)
-- Objetivo : Crear la tabla final del dashboard con las métricas de riesgo:
--            tasa real, variaciones del tipo de cambio, promedios móviles,
--            cambio anual de la morosidad y semáforos por pregunta de negocio.
-- Entrada  : bcrp_analytics.macro_ancho   (01_pivot.sql)
-- Salida   : bcrp_analytics.fact_macro_mensual  (la tabla que lee Power BI)
--
-- Preguntas de negocio:
--   P1 ¿La política monetaria aprieta o afloja?   → tasa real, inflación vs. meta
--   P2 ¿Hay presión cambiaria?                   → variación del tipo de cambio
--   P3 ¿El crédito crece y la cartera se deteriora? → crédito y morosidad
-- =============================================================================

CREATE OR REPLACE TABLE bcrp_analytics.fact_macro_mensual AS
WITH base AS (
  SELECT
    *,

    -- P1. Tasa real ex post = tasa de referencia − inflación a 12 meses.
    --     Negativa = política monetaria expansiva (el crédito es "barato").
    tasa_referencia - inflacion AS tasa_real,

    -- P1. Distancia al techo del rango meta del BCRP (1% a 3%).
    inflacion - 3 AS inflacion_sobre_meta,

    -- P2. Variación del tipo de cambio. LAG(x, n) trae el valor de n filas
    --     antes según el orden de fecha: 1 = mes anterior, 12 = mismo mes del año pasado.
    (tipo_cambio / LAG(tipo_cambio, 1)  OVER (ORDER BY fecha) - 1) * 100 AS tc_var_mensual,
    (tipo_cambio / LAG(tipo_cambio, 12) OVER (ORDER BY fecha) - 1) * 100 AS tc_var_anual,

    -- P2. Promedio móvil de 3 meses: suaviza el ruido mensual.
    AVG(tipo_cambio) OVER (ORDER BY fecha ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS tc_prom_3m,

    -- P3. Cambio de la morosidad frente a hace 12 meses, en puntos porcentuales.
    morosidad - LAG(morosidad, 12) OVER (ORDER BY fecha) AS morosidad_var_12m_pp,

    -- P3. Brecha de la morosidad de un banco de consumo frente al total de la banca.
    morosidad_ripley - morosidad AS brecha_morosidad_ripley_pp,

    -- P3. Promedio móvil de 3 meses del crecimiento del crédito de consumo.
    AVG(credito_consumo) OVER (ORDER BY fecha ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS credito_consumo_prom_3m

  FROM bcrp_analytics.macro_ancho
)
SELECT
  *,

  -- Semáforos (CASE WHEN). Umbrales de referencia, documentados en el README.
  CASE
    WHEN inflacion IS NULL                 THEN NULL
    WHEN inflacion BETWEEN 1 AND 3         THEN 'Verde'      -- dentro del rango meta
    WHEN inflacion > 3 AND inflacion <= 4  THEN 'Amarillo'   -- ligeramente por encima
    ELSE 'Rojo'                                              -- muy alta (> 4%) o muy baja (< 1%)
  END AS semaforo_inflacion,

  CASE
    WHEN tasa_real IS NULL THEN NULL
    WHEN tasa_real < 0     THEN 'Expansiva'
    WHEN tasa_real < 2     THEN 'Neutral'
    ELSE 'Contractiva'
  END AS postura_monetaria,

  -- Solo la depreciación es riesgo: encarece la deuda en US$ de quien gana en S/
  -- (descalce cambiario). La versión anterior usaba ABS() y marcaba rojo también
  -- las apreciaciones (mar-jun 2026: el sol se apreció ~6%), lo cual no es riesgo de crédito.
  CASE
    WHEN tc_var_anual IS NULL THEN NULL
    WHEN tc_var_anual <= 2.5  THEN 'Verde'      -- estable o el sol se aprecia
    WHEN tc_var_anual <= 5    THEN 'Amarillo'   -- depreciación moderada
    ELSE 'Rojo'                                 -- depreciación > 5% en 12 meses
  END AS semaforo_tipo_cambio,

  CASE
    WHEN morosidad_var_12m_pp IS NULL THEN NULL
    WHEN morosidad_var_12m_pp <= 0    THEN 'Verde'      -- la morosidad baja o se mantiene
    WHEN morosidad_var_12m_pp <= 0.3  THEN 'Amarillo'
    ELSE 'Rojo'                                         -- sube más de 0,3 pp en un año
  END AS semaforo_morosidad

FROM base;


-- Revisión rápida (ejecutar aparte):
-- SELECT fecha, inflacion, tasa_real, postura_monetaria, tc_var_anual,
--        semaforo_tipo_cambio, morosidad, morosidad_var_12m_pp, semaforo_morosidad
-- FROM bcrp_analytics.fact_macro_mensual
-- ORDER BY fecha DESC;
