-- =============================================
-- 03_validacao_trata_brasil.sql
-- O que faz: Compara os indicadores do SINISA (ano de ref. 2024) calculados a partir
--            da nossa base com os valores publicados no Ranking do Saneamento 2026
--            do Instituto Trata Brasil (GO Associados) para os 7 municípios do PR
--            que estão entre os 100 mais populosos.
-- Fontes: data/processed/sinisa_pr_2024_*.parquet (scripts/02_carga_sinisa.py)
--         data/processed/trata_brasil_ranking2026_pr.csv (transcrito do Quadro 32 do
--         estudo "Ranking do Saneamento 2026", GO Associados / Instituto Trata Brasil)
-- Correspondência SNIS -> SINISA usada pelo Trata Brasil (Quadro 2 do estudo):
--   IN055 -> IAG0001 | IN023 -> IAG0002 | IN056 -> IES0001 | IN024 -> IES0002
--   IN046 -> IES2003 | IN049 -> IAG2013 | IN051 -> IAG2015
-- =============================================

CREATE OR REPLACE VIEW tb AS
SELECT * FROM read_csv('data/processed/trata_brasil_ranking2026_pr.csv',
                       types = {'id_municipio': 'VARCHAR'});

CREATE OR REPLACE VIEW nossa AS
SELECT a.id_municipio,
       a.IAG0001, a.IAG2013, a.IAG2015,
       e.IES0001, e.IES2003
FROM 'data/processed/sinisa_pr_2024_agua_indicadores.parquet' a
LEFT JOIN 'data/processed/sinisa_pr_2024_esgoto_indicadores.parquet' e USING (id_municipio);

-- Uma linha por município x indicador, com a diferença em pontos (nossa - Trata Brasil)
CREATE OR REPLACE TABLE validacao_tb AS
WITH lado_a_lado AS (
    SELECT tb.municipio, tb.ranking_2026,
           n.IAG0001, tb.tb_IAG0001,
           n.IES0001, tb.tb_IES0001,
           n.IES2003, tb.tb_IES2003,
           n.IAG2013, tb.tb_IAG2013,
           n.IAG2015, tb.tb_IAG2015
    FROM tb LEFT JOIN nossa n USING (id_municipio)
)
SELECT municipio, ranking_2026, indicador, nosso, trata_brasil,
       round(nosso - trata_brasil, 2) AS diferenca
FROM (
    SELECT municipio, ranking_2026, 'IAG0001 atend. total água (%)'   AS indicador, IAG0001 AS nosso, tb_IAG0001 AS trata_brasil FROM lado_a_lado
    UNION ALL SELECT municipio, ranking_2026, 'IES0001 atend. total esgoto (%)', IES0001, tb_IES0001 FROM lado_a_lado
    UNION ALL SELECT municipio, ranking_2026, 'IES2003 esgoto tratado / água consumida (%)', IES2003, tb_IES2003 FROM lado_a_lado
    UNION ALL SELECT municipio, ranking_2026, 'IAG2013 perdas na distribuição (%)', IAG2013, tb_IAG2013 FROM lado_a_lado
    UNION ALL SELECT municipio, ranking_2026, 'IAG2015 perdas por ligação (L/lig/dia)', IAG2015, tb_IAG2015 FROM lado_a_lado
)
ORDER BY indicador, ranking_2026;

SELECT * FROM validacao_tb;

-- Resumo: quantos batem (diferença absoluta <= 0,01) por indicador
SELECT indicador,
       count(*) AS municipios,
       count(*) FILTER (WHERE abs(diferenca) <= 0.01) AS iguais,
       max(abs(diferenca)) AS maior_diferenca
FROM validacao_tb
GROUP BY indicador
ORDER BY indicador;
