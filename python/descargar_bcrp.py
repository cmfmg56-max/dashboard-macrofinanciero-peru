"""
Descarga las series del BCRP (BCRPData API) y las guarda en data/raw/.

Uso:
    pip install requests pandas
    python descargar_bcrp.py

Formato de la API:
    https://estadisticas.bcrp.gob.pe/estadisticas/series/api/{codigo}/json/{inicio}/{fin}
    Para series mensuales, inicio y fin van como AAAA-M (ej. 2015-1).
"""

import json
import re
from pathlib import Path

import pandas as pd
import requests

# ---------------------------------------------------------------------------
# Configuración
# ---------------------------------------------------------------------------
SERIES = {
    "inflacion": "PN01273PM",
    "inflacion_subyacente": "PN01279PM",
    "tasa_referencia": "PD04722MM",
    "tipo_cambio": "PN01206PM",
    "credito_var": "PN00539MM",
    "credito_saldo": "PN00535MM",
    "credito_empresas": "PN00536MM",
    "credito_consumo": "PN00537MM",
    "credito_hipotecario": "PN00538MM",
    "morosidad": "PN07746EM",
    "morosidad_falabella": "PN07739EM",
    "morosidad_ripley": "PN07741EM",
    "morosidad_mibanco": "PN07737EM",
}

INICIO = "2015-1"
FIN = "2026-12"          # si un mes aún no existe, la API simplemente no lo devuelve
CARPETA = Path("data/raw")
URL = "https://estadisticas.bcrp.gob.pe/estadisticas/series/api/{codigo}/json/{inicio}/{fin}"

MESES = {"Ene": 1, "Feb": 2, "Mar": 3, "Abr": 4, "May": 5, "Jun": 6,
         "Jul": 7, "Ago": 8, "Sep": 9, "Set": 9, "Oct": 10, "Nov": 11, "Dic": 12}


# ---------------------------------------------------------------------------
# Funciones
# ---------------------------------------------------------------------------
def periodo_a_fecha(periodo: str) -> pd.Timestamp:
    """Convierte 'Ene.2015' o 'Ene15' en 2015-01-01."""
    m = re.match(r"([A-Za-z]{3})\.?(\d{2,4})", periodo.strip())
    if not m:
        raise ValueError(f"Periodo no reconocido: {periodo}")
    mes = MESES[m.group(1).capitalize()]
    anio = int(m.group(2))
    if anio < 100:                      # año de 2 dígitos
        anio += 1900 if anio >= 50 else 2000
    return pd.Timestamp(year=anio, month=mes, day=1)


def descargar_serie(codigo: str) -> pd.DataFrame:
    url = URL.format(codigo=codigo, inicio=INICIO, fin=FIN)
    r = requests.get(url, timeout=30)
    r.raise_for_status()
    datos = json.loads(r.content.decode("utf-8-sig", errors="replace"))

    filas = []
    for p in datos["periods"]:
        valor = p["values"][0]
        filas.append({
            "fecha": periodo_a_fecha(p["name"]),
            # 'n.d.' u otro texto -> NaN (en BigQuery quedará como NULL)
            "valor": pd.to_numeric(valor, errors="coerce"),
        })
    df = pd.DataFrame(filas)
    df["codigo"] = codigo
    return df


# ---------------------------------------------------------------------------
# Programa principal
# ---------------------------------------------------------------------------
def main():
    CARPETA.mkdir(parents=True, exist_ok=True)
    todas = []

    for nombre, codigo in SERIES.items():
        try:
            df = descargar_serie(codigo)
        except Exception as e:          # una serie que falla no detiene las demás
            print(f"ERROR  {nombre:<22} {codigo}: {e}")
            continue

        df.to_csv(CARPETA / f"{nombre}.csv", index=False, encoding="utf-8")
        df["serie"] = nombre
        todas.append(df)
        print(f"OK     {nombre:<22} {codigo}: {len(df)} meses "
              f"({df['fecha'].min():%Y-%m} a {df['fecha'].max():%Y-%m}), "
              f"{df['valor'].isna().sum()} sin dato")

    # Un solo archivo en formato largo (fecha, serie, codigo, valor):
    # es el más cómodo para subir a BigQuery como una sola tabla.
    if todas:
        largo = pd.concat(todas)[["fecha", "serie", "codigo", "valor"]]
        largo.to_csv(CARPETA / "bcrp_series_largo.csv", index=False, encoding="utf-8")
        print(f"\nArchivo combinado: {CARPETA / 'bcrp_series_largo.csv'} ({len(largo)} filas)")


if __name__ == "__main__":
    main()
