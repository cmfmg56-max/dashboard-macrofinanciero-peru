-- =============================================================================
-- 03_controles.sql
-- Proyecto : Dashboard macrofinanciero del Perú (BCRP → BigQuery → Power BI)
-- Objetivo : Controles de calidad de los datos. Cada consulta se ejecuta por
--            separado y su resultado se revisa antes de construir el dashboard.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- Control 1: completitud de la carga
-- Esperado: 13 series; 143 meses (ene-15 a nov-26) para inflación, subyacente y
-- tipo de cambio; 142 meses (ene-15 a oct-26) para el resto; 0 nulos.
-- Resultado (18-12-2026): OK, 1.849 filas en total.
-- -----------------------------------------------------------------------------
SELECT
  serie,
  COUNT(*)               AS meses,
  MIN(fecha)             AS desde,
  MAX(fecha)             AS hasta,
  COUNTIF(valor IS NULL) AS nulos
FROM bcrp_raw.series
GROUP BY serie
ORDER BY serie;


-- -----------------------------------------------------------------------------
-- Control 2: morosidad negativa (motiva el corte desde ene-2018 en 01_pivot.sql)
-- Esperado: filas solo antes de 2018. Si aparece alguna desde 2018, revisar.
-- -----------------------------------------------------------------------------
SELECT serie, MIN(fecha) AS primer_mes, MAX(fecha) AS ultimo_mes, COUNT(*) AS meses_negativos
FROM bcrp_raw.series
WHERE serie LIKE 'morosidad%' AND valor < 0
GROUP BY serie
ORDER BY serie;


-- -----------------------------------------------------------------------------
-- Control 3: meses con el valor exactamente repetido de un año a otro
-- (detecta copias como feb-15 = feb-16 en la morosidad)
-- -----------------------------------------------------------------------------
SELECT
  serie,
  fecha,
  valor,
  LAG(valor, 12) OVER (PARTITION BY serie ORDER BY fecha) AS valor_hace_12_meses
FROM bcrp_raw.series
WHERE serie <> 'tasa_referencia'   -- la tasa puede repetirse legítimamente
QUALIFY valor = LAG(valor, 12) OVER (PARTITION BY serie ORDER BY fecha)
ORDER BY serie, fecha;


-- -----------------------------------------------------------------------------
-- Control 4: saltos bruscos en el crecimiento del crédito (> 3 puntos en un mes)
-- Esperado: aparecen mar-18 y mar-19 en consumo e hipotecario (dato puntual).
-- -----------------------------------------------------------------------------
SELECT
  serie,
  fecha,
  valor,
  valor - LAG(valor) OVER (PARTITION BY serie ORDER BY fecha) AS cambio_vs_mes_anterior
FROM bcrp_raw.series
WHERE serie IN ('credito_var', 'credito_empresas', 'credito_consumo', 'credito_hipotecario')
QUALIFY ABS(valor - LAG(valor) OVER (PARTITION BY serie ORDER BY fecha)) > 3
ORDER BY serie, fecha;


-- -----------------------------------------------------------------------------
-- Control 5: validación cruzada del crecimiento del crédito
-- El crecimiento calculado con el saldo (LAG de 12 meses) debe coincidir con
-- la serie oficial PN00539MM. Esperado: diferencia cercana a 0.
-- -----------------------------------------------------------------------------
SELECT
  fecha,
  credito_var                                                                AS crecimiento_bcrp,
  ROUND((credito_saldo / LAG(credito_saldo, 12) OVER (ORDER BY fecha) - 1) * 100, 2) AS crecimiento_calculado,
  ROUND(credito_var - (credito_saldo / LAG(credito_saldo, 12) OVER (ORDER BY fecha) - 1) * 100, 2) AS diferencia
FROM bcrp_analytics.macro_ancho
WHERE credito_saldo IS NOT NULL
ORDER BY fecha DESC;


-- -----------------------------------------------------------------------------
-- Control 6: continuidad del calendario en la tabla final
-- LAG(x, 1) y LAG(x, 12) suponen que no falta ningún mes. Si faltara uno,
-- la "variación anual" compararía contra el mes equivocado.
-- Esperado: 143 meses, ninguno con salto distinto de 1 mes.
-- -----------------------------------------------------------------------------
SELECT
  COUNT(*)                                       AS meses,
  MIN(fecha)                                     AS desde,
  MAX(fecha)                                     AS hasta,
  DATE_DIFF(MAX(fecha), MIN(fecha), MONTH) + 1   AS meses_esperados,
  COUNTIF(salto <> 1)                            AS saltos_irregulares
FROM (
  SELECT fecha,
         DATE_DIFF(fecha, LAG(fecha) OVER (ORDER BY fecha), MONTH) AS salto
  FROM bcrp_analytics.fact_macro_mensual
);


-- -----------------------------------------------------------------------------
-- Control 7: distribución de los semáforos por año (revisión de las reglas)
-- Sirve para ver si los umbrales tienen sentido: p. ej. el semáforo cambiario
-- debe salir Rojo en 2021 (depreciación fuerte) y no en mar-jun 2026 (apreciación).
-- -----------------------------------------------------------------------------
SELECT
  EXTRACT(YEAR FROM fecha)                       AS anio,
  COUNTIF(semaforo_inflacion   = 'Rojo')         AS meses_rojo_inflacion,
  COUNTIF(postura_monetaria    = 'Expansiva')    AS meses_expansiva,
  COUNTIF(semaforo_tipo_cambio = 'Rojo')         AS meses_rojo_tc,
  COUNTIF(semaforo_morosidad   = 'Rojo')         AS meses_rojo_morosidad
FROM bcrp_analytics.fact_macro_mensual
GROUP BY anio
ORDER BY anio;
