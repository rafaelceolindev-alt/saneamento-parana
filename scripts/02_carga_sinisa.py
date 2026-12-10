# =============================================
# 02_carga_sinisa.py
# O que faz: Lê as planilhas da Base Municipal do SINISA 2025 (ano de referência 2024),
#            filtra uma UF (padrão: PR) ou mantém o Brasil todo, e salva em Parquet,
#            mais um dicionário código -> descrição.
# Fonte: Ministério das Cidades, Resultados SINISA 2025
#   https://www.gov.br/cidades/pt-br/acesso-a-informacao/acoes-e-programas/saneamento/sinisa/resultados-sinisa/resultados-sinisa-2025
#   Arquivos: SINISA_Resultados_Ref2024.zip (água, versão retificada em 25/05/2026)
#             SINISA_ESGOTO_Planilhas_2024.zip (esgoto, publicado em 18/12/2025)
#   Os zips devem estar descompactados em data/raw/sinisa_2024/ (pasta fora do git).
# Saída: data/processed/sinisa_<uf>_2024_<modulo>_<tabela>.parquet (uf = pr ou br)
#        data/processed/sinisa_dicionario_2024.csv
# Uso: python3 scripts/02_carga_sinisa.py [PR|BR]   (requer duckdb, openpyxl, pandas)
#      BR = todos os municípios do país, sem filtro de UF.
# =============================================
import glob
import os
import sys

import duckdb
import openpyxl
import pandas as pd

RAW = "data/raw/sinisa_2024"
OUT = "data/processed"

# (módulo, tabela, padrão do arquivo)
ARQUIVOS = [
    ("agua", "indicadores", "**/SINISA_AGUA_Indicadores_Base Municipal_2024*.xlsx"),
    ("agua", "info_tecnica", "**/SINISA_AGUA_Informações_Gestão Técnica de Água_Base Municipal_2024*.xlsx"),
    ("agua", "info_financeira", "**/SINISA_AGUA_Informações_Gestão Administrativa e Financeira_Base Municipal_2024*.xlsx"),
    ("esgoto", "indicadores", "**/SINISA_ESGOTO_Indicadores_Base Municipal_2024*.xlsx"),
    ("esgoto", "info_tecnica", "**/SINISA_ESGOTO_Informações_Gestão Técnica de Esgoto_Base Municipal_2024*.xlsx"),
    ("esgoto", "info_financeira", "**/SINISA_ESGOTO_Informações_Gestão Administrativa e Financeira_Base Municipal_2024*.xlsx"),
]

# Colunas de identificação: código SINISA -> nome amigável
ID_COLS = {
    "cod_IBGE": "id_municipio",
    "Macrorregião": "macrorregiao",
    "Município": "municipio",
    "UF": "sigla_uf",
    "Capital": "capital",
    "RM/RIDE": "rm_ride",
    "RM / RIDE": "rm_ride",
    "CAD0002": "natureza_juridica",
    "CAD0003": "abrangencia",
    "CAD0005": "prestador",
    "CAD0006": "sigla_prestador",
}


def ler_planilha(caminho, uf="PR"):
    """Retorna (codigos, descricoes, unidades, linhas) da primeira aba; uf='BR' não filtra."""
    ws = openpyxl.load_workbook(caminho, read_only=True, data_only=True).worksheets[0]
    linhas = list(ws.iter_rows(values_only=True))
    # A linha de códigos é a que começa com 'cod_IBGE'; a de descrições fica 2 acima
    # (na planilha de água as unidades ficam entre elas).
    i_cod = next(i for i, r in enumerate(linhas[:30]) if r[0] == "cod_IBGE")
    i_desc = next(i for i in range(i_cod - 1, -1, -1)
                  if linhas[i][0] in ("Codigo do IBGE", "Código do IBGE"))
    codigos = [c.strip() if isinstance(c, str) else c for c in linhas[i_cod]]
    descricoes = linhas[i_desc]
    unidades = linhas[i_desc + 1] if i_desc + 1 < i_cod else [None] * len(codigos)
    i_uf = codigos.index("UF")
    dados = [r for r in linhas[i_cod + 1:]
             if r[0] is not None and (uf == "BR" or r[i_uf] == uf)]
    return codigos, descricoes, unidades, dados


def main(uf="PR"):
    os.makedirs(OUT, exist_ok=True)
    con = duckdb.connect()
    dicionario = []
    for modulo, tabela, padrao in ARQUIVOS:
        achados = sorted(glob.glob(os.path.join(RAW, padrao), recursive=True))
        if len(achados) != 1:
            raise SystemExit(f"Esperava 1 arquivo para {padrao}, achei {len(achados)}: {achados}")
        codigos, descricoes, unidades, dados = ler_planilha(achados[0], uf)
        # Descarta colunas sem código (sobras vazias no fim de algumas planilhas)
        manter = [j for j, c in enumerate(codigos) if c is not None]
        vazias = [j for j, c in enumerate(codigos)
                  if c is None and any(r[j] not in (None, "") for r in dados)]
        if vazias:
            raise SystemExit(f"Colunas sem código mas com dados em {achados[0]}: {vazias}")
        codigos = [codigos[j] for j in manter]
        descricoes = [descricoes[j] for j in manter]
        unidades = [unidades[j] for j in manter]
        dados = [[r[j] for j in manter] for r in dados]
        nomes = [ID_COLS.get(c, c) for c in codigos]
        for c, d, u in zip(codigos, descricoes, unidades):
            if c not in ID_COLS:
                desc = " ".join(str(d).split()) if d else None
                dicionario.append((modulo, tabela, c, desc, u))

        df = pd.DataFrame(dados, columns=nomes)
        # Coluna numérica: só números ou o aviso "Não calculado (...)" do SINISA,
        # que vira nulo. Qualquer outro texto (Sim/Não, datas, tipos de contrato) fica texto.
        for col in df.columns:
            if col in ID_COLS.values():
                continue
            valores = df[col].dropna()
            textos = valores[valores.map(lambda v: isinstance(v, str))]
            if all(t.startswith("Não calculado") for t in textos):
                df[col] = pd.to_numeric(df[col].where(~df[col].isin(textos)), errors="raise")
            else:
                df[col] = df[col].map(lambda v: None if v is None else str(v))
        df["id_municipio"] = df["id_municipio"].astype(int).astype(str)
        df.insert(0, "ano", 2024)
        destino = os.path.join(OUT, f"sinisa_{uf.lower()}_2024_{modulo}_{tabela}.parquet")
        con.register("df", df)
        con.execute(f"COPY df TO '{destino}' (FORMAT parquet)")
        con.unregister("df")
        print(f"{destino}: {len(df)} linhas, {len(df.columns)} colunas "
              f"({achados[0].split('/')[-1]})")

    pd.DataFrame(dicionario, columns=["modulo", "tabela", "codigo", "descricao", "unidade"]) \
        .drop_duplicates(subset=["modulo", "codigo"]) \
        .to_csv(os.path.join(OUT, "sinisa_dicionario_2024.csv"), index=False)
    print(f"{OUT}/sinisa_dicionario_2024.csv")


if __name__ == "__main__":
    main(sys.argv[1].upper() if len(sys.argv) > 1 else "PR")
