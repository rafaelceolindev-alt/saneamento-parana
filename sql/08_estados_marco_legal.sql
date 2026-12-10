-- =============================================
-- 08_estados_marco_legal.sql
-- O que faz: Calcula, para cada UF e para o Brasil, os indicadores do SINISA (ano de
--            ref. 2024) que medem a distância até as metas do Novo Marco Legal do
--            Saneamento (Lei 14.026/2020) e o tamanho do desafio em pessoas.
--            Grava data/processed/estados_marco_legal_2024.csv (usado no painel).
-- Entrada: data/processed/sinisa_br_2024_*.parquet  (python3 scripts/02_carga_sinisa.py BR)
--          data/processed/sinisa_uf_2024_*.parquet  (python3 scripts/03_carga_sinisa_uf.py)
-- Metodologia (a mesma do Ranking do Saneamento 2026, Trata Brasil):
--   - universo: municípios que responderam o módulo de água (5.144 no país);
--   - esgoto: população atendida / população desses municípios (sem rede = zero);
--   - perdas: valor OFICIAL do consolidado por UF do SINISA (IAG2013 e volumes da
--     planilha "Consolidado UF_MR_BR", scripts/03_carga_sinisa_uf.py). Somar municípios
--     não serve aqui: em RJ (50,5% oficial x 65,9% somando) e SC parte da água é vendida
--     no atacado entre prestadores e a importação não aparece no município comprador;
--   - tratamento: (esgoto tratado + exportado p/ tratamento) / água consumida.
--   Conferência: o total Brasil dá 84,1% água, 56,7% esgoto, 51,8% tratamento e 39,5%
--   perdas, os mesmos do Quadro 1 do Trata Brasil. Água e tratamento também batem UF a UF
--   com o consolidado oficial. Esgoto difere de propósito: o SINISA exclui os municípios
--   sem resposta do módulo de esgoto (Brasil 62,3%); o Trata Brasil os conta como zero.
-- Metas: água 99%, esgoto 90% (Lei 14.026/2020); perdas 25% (Portaria 490/2021,
--   citada pelo Trata Brasil). "Tratamento" usa a referência de 80% do ranking; a meta
--   legal de 90% é de coleta E tratamento por população, que o SINISA não mede
--   diretamente por município.
-- =============================================

CREATE OR REPLACE VIEW m AS
SELECT a.sigla_uf, a.macrorregiao, a.id_municipio,
       a.DFE0001                                              AS pop,
       a.GTA0001 + a.GTA0002                                  AS pop_agua,
       coalesce(e.GTE0001, 0) + coalesce(e.GTE0002, 0)        AS pop_esgoto,
       coalesce(e.GTE1014, 0) + coalesce(e.GTE1013, 0)        AS esg_tratado,
       a.GTA1211                                              AS agua_consumida,
       a.GTA1001 + a.GTA1009 - a.GTA1203                      AS vol_disponivel,
       a.GTA1001 + a.GTA1009 - a.GTA1207 - a.GTA1211 - a.GTA1203 AS vol_perdido,
       coalesce(f.GFI2024, 0) + coalesce(fe.GFI2124, 0)      AS invest_prestador
FROM 'data/processed/sinisa_br_2024_agua_info_tecnica.parquet' a
LEFT JOIN 'data/processed/sinisa_br_2024_esgoto_info_tecnica.parquet' e USING (id_municipio)
LEFT JOIN 'data/processed/sinisa_br_2024_agua_info_financeira.parquet' f USING (id_municipio)
LEFT JOIN 'data/processed/sinisa_br_2024_esgoto_info_financeira.parquet' fe USING (id_municipio);

CREATE OR REPLACE TABLE estados AS
WITH agg AS (
    SELECT sigla_uf, any_value(macrorregiao) AS regiao,
           count(*)                AS municipios_com_dados,
           sum(pop)                AS pop,
           sum(pop_agua)           AS pop_agua,
           sum(pop_esgoto)         AS pop_esgoto,
           sum(esg_tratado)        AS esg_tratado,
           sum(agua_consumida)     AS agua_consumida,
           sum(vol_disponivel)     AS vol_disponivel,
           sum(vol_perdido)        AS vol_perdido,
           sum(invest_prestador)   AS invest_prestador
    FROM m GROUP BY sigla_uf
    UNION ALL
    SELECT 'BR', 'Brasil', count(*), sum(pop), sum(pop_agua), sum(pop_esgoto), sum(esg_tratado),
           sum(agua_consumida), sum(vol_disponivel), sum(vol_perdido), sum(invest_prestador)
    FROM m
)
SELECT agg.sigla_uf, regiao, municipios_com_dados, pop,
       round(100 * pop_agua / pop, 1)                                  AS agua_pct,
       round(100 * pop_esgoto / pop, 1)                                AS esgoto_pct,
       round(100 * esg_tratado / agua_consumida, 1)                    AS tratamento_pct,
       round(oi.IAG2013, 1)                                             AS perdas_pct,
       round(invest_prestador / pop, 0)                                AS invest_hab,
       -- pessoas que ainda precisam ser atendidas para bater a meta
       round(greatest(0, 0.99 * pop - pop_agua))                       AS faltam_agua,
       round(greatest(0, 0.90 * pop - pop_esgoto))                     AS faltam_esgoto,
       -- água perdida por ano, em milhões de m³
       round((o.GTA1001 + o.GTA1009 - o.GTA1207 - o.GTA1211 - o.GTA1203) / 1000, 1) AS perdido_mi_m3,
       round(100 * pop_esgoto / pop - oe.IES0001, 1)                   AS dif_esgoto_vs_oficial,
       -- quantas das 3 metas (água 99, esgoto 90, perdas 25) o estado já cumpre
       (CASE WHEN 100 * pop_agua / pop >= 99 THEN 1 ELSE 0 END
        + CASE WHEN 100 * pop_esgoto / pop >= 90 THEN 1 ELSE 0 END
        + CASE WHEN oi.IAG2013 <= 25 THEN 1 ELSE 0 END)               AS metas_cumpridas
FROM agg
-- No consolidado, 'SE' é Sergipe e também a região Sudeste: tiramos as linhas de região
JOIN (FROM 'data/processed/sinisa_uf_2024_agua_indicadores.parquet' WHERE nome NOT IN
      ('Norte', 'Nordeste', 'Sudeste', 'Sul', 'Centro-Oeste')) oi ON oi.sigla = agg.sigla_uf
JOIN (FROM 'data/processed/sinisa_uf_2024_agua_info_tecnica.parquet' WHERE nome NOT IN
      ('Norte', 'Nordeste', 'Sudeste', 'Sul', 'Centro-Oeste')) o ON o.sigla = agg.sigla_uf
JOIN (FROM 'data/processed/sinisa_uf_2024_esgoto_indicadores.parquet' WHERE nome NOT IN
      ('Norte', 'Nordeste', 'Sudeste', 'Sul', 'Centro-Oeste')) oe ON oe.sigla = agg.sigla_uf
ORDER BY agg.sigla_uf = 'BR', esgoto_pct;

SELECT * FROM estados;

COPY estados TO 'data/processed/estados_marco_legal_2024.csv' (HEADER);
