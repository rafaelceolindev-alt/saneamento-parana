# =============================================
# 03_carga_sinisa_uf.py
# O que faz: Lê as planilhas "Consolidado UF_MR_BR" do SINISA 2025 (ano de ref. 2024),
#            que trazem os valores oficiais por UF, macrorregião e Brasil, e grava em
#            Parquet (uma linha por UF/região/Brasil, colunas = códigos SINISA).
# Fonte: mesmos zips de scripts/02_carga_sinisa.py, descompactados em data/raw/sinisa_2024/
# Saída: data/processed/sinisa_uf_2024_<modulo>_<tabela>.parquet
# Uso: python3 scripts/03_carga_sinisa_uf.py
# =============================================
import glob
import os

import duckdb
import openpyxl
import pandas as pd

RAW = "data/raw/sinisa_2024"
OUT = "data/processed"

ARQUIVOS = [
    ("agua", "indicadores", "**/SINISA_AGUA_Indicadores_UF_MR_BR_2024*.xlsx"),
    ("agua", "info_tecnica", "**/SINISA_AGUA_Informações_Gestão Técnica de Água_UF_MR_BR_2024*.xlsx"),
    ("esgoto", "indicadores", "**/SINISA_ESGOTO_Indicadores_UF_MR_BR_2024*.xlsx"),
    ("esgoto", "info_tecnica", "**/SINISA_ESGOTO_Informações_Gestão Técnica de Esgoto_UF_MR_BR_2024*.xlsx"),
]


def ler(caminho):
    ws = openpyxl.load_workbook(caminho, read_only=True, data_only=True).worksheets[0]
    linhas = list(ws.iter_rows(values_only=True))
    # Linha de códigos: começa com 'UF/Macrorregião' e tem códigos SINISA (ex.: IAG0001)
    i_cod = next(i for i, r in enumerate(linhas[:30])
                 if r and r[0] == "UF/Macrorregião"
                 and any(isinstance(x, str) and x[:3] in ("IAG", "IES", "GTA", "GTE", "DFE")
                         for x in r))
    codigos = [c.strip() if isinstance(c, str) else c for c in linhas[i_cod]]
    codigos[0], codigos[1] = "nome", "sigla"
    manter = [j for j, c in enumerate(codigos) if c is not None]
    dados = [[r[j] for j in manter] for r in linhas[i_cod + 1:] if r and r[1]]
    df = pd.DataFrame(dados, columns=[codigos[j] for j in manter])
    for col in df.columns[2:]:
        df[col] = pd.to_numeric(df[col], errors="coerce")
    df["nome"] = df["nome"].astype(str).str.strip()
    df["sigla"] = df["sigla"].astype(str).str.strip()
    return df


def main():
    con = duckdb.connect()
    for modulo, tabela, padrao in ARQUIVOS:
        achados = sorted(glob.glob(os.path.join(RAW, padrao), recursive=True))
        if len(achados) != 1:
            raise SystemExit(f"Esperava 1 arquivo para {padrao}, achei {achados}")
        df = ler(achados[0])
        destino = os.path.join(OUT, f"sinisa_uf_2024_{modulo}_{tabela}.parquet")
        con.register("df", df)
        con.execute(f"COPY df TO '{destino}' (FORMAT parquet)")
        con.unregister("df")
        print(f"{destino}: {len(df)} linhas ({', '.join(df['sigla'].head(4))}...)")


if __name__ == "__main__":
    main()
