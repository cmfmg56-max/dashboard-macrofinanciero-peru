-- =============================================================================
-- 01_pivot.sql
-- Proyecto : Dashboard macrofinanciero del Perú (BCRP → BigQuery → Power BI)
-- Objetivo : Convertir la tabla larga bcrp_raw.series (una fila por mes y serie)
--            en bcrp_analytics.macro_ancho (una fila por mes, una columna por
--            indicador), lista para calcular variaciones y la tasa real.
-- Entrada  : bcrp_raw.series   (fecha DATE, serie STRING, codigo STRING, valor FLOAT64)
-- Salida   : bcrp_analytics.macro_ancho (143 filas: ene-2015 a nov-2026)
-- =============================================================================

-- Dataset donde guardamos las tablas ya transformadas
CREATE SCHEMA IF NOT EXISTS bcrp_analytics;

CREATE OR REPLACE TABLE bcrp_analytics.macro_ancho AS
WITH limpio AS (
  SELECT
    fecha,
    serie,
    -- La morosidad del BCRP (cartera atrasada neta / colocaciones netas) es
    -- negativa entre ene-2015 y dic-2017 y salta a ~3% en ene-2018: cambio de
    -- definición. Además repite meses idénticos (feb-15 = feb-16, dic-15 = dic-16).
    -- Decisión: usar la morosidad solo desde ene-2018; antes queda como NULL.
    CASE
      WHEN serie LIKE 'morosidad%' AND fecha < '2018-01-01' THEN NULL
      ELSE valor
    END AS valor
  FROM bcrp_raw.series
)
SELECT *
FROM limpio
-- PIVOT: cada valor de 'serie' pasa a ser una columna.
-- MAX() es obligatorio porque PIVOT siempre agrega; como hay un solo valor
-- por mes y serie, MAX simplemente devuelve ese valor.
PIVOT (
  MAX(valor) FOR serie IN (
    'inflacion',            -- PN01273PM  IPC Lima, var% 12 meses
    'inflacion_subyacente', -- PN01279PM  IPC subyacente, var% 12 meses
    'tasa_referencia',      -- PD04722MM  tasa de referencia BCRP (%)
    'tipo_cambio',          -- PN01206PM  interbancario venta, promedio (S/ por US$)
    'credito_var',          -- PN00539MM  crédito sector privado, crecimiento anual (%)
    'credito_saldo',        -- PN00535MM  crédito sector privado, saldo (millones S/)
    'credito_empresas',     -- PN00536MM  crédito a empresas, crecimiento anual (%)
    'credito_consumo',      -- PN00537MM  crédito de consumo, crecimiento anual (%)
    'credito_hipotecario',  -- PN00538MM  crédito hipotecario, crecimiento anual (%)
    'morosidad',            -- PN07746EM  morosidad empresas bancarias (%)
    'morosidad_falabella',  -- PN07739EM
    'morosidad_ripley',     -- PN07741EM
    'morosidad_mibanco'     -- PN07737EM
  )
);
