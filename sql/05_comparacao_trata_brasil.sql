-- =============================================
-- 05_comparacao_trata_brasil.sql
-- O que faz: Coloca o Paraná inteiro (SINISA, ano de ref. 2024) ao lado do que o
--            Ranking do Saneamento 2026 (Instituto Trata Brasil / GO Associados) conclui
--            para o Brasil e para os 7 municípios do PR que estão no ranking.
-- Referências do ranking usadas aqui (todas do estudo):
--   Brasil 2024 (Quadro 1): IAG0001 84,1% | IES0001 56,7% | IES2003 51,8% |
--                           IAG2013 39,5% | IAG2015 349,1 L/lig/dia
--   Metas/limites: água 99% e esgoto 90% (Novo Marco Legal); tratamento 80% (critério
--   do ranking); perdas na distribuição 25% e perdas por ligação 216 L/lig/dia
--   (Portaria 490/2021, citada no estudo); investimento necessário R$ 225/hab/ano.
-- Metodologia de agregação: como o Trata Brasil, somamos população atendida e dividimos
--   pela população de TODOS os municípios com água (quem não tem rede de esgoto entra
--   com zero). O consolidado oficial do SINISA usa só municípios que responderam o
--   módulo de esgoto e por isso dá valores maiores.
-- Perdas agregadas: o denominador desconta a água exportada (GTA1203) porque, somando
--   municípios, a mesma água aparece como produzida em um e importada em outro. Com isso
--   o PR dá 33,4%, igual ao consolidado oficial do SINISA (sem o desconto daria 28,8%).
-- =============================================

CREATE OR REPLACE VIEW ag AS
SELECT i.id_municipio, i.municipio, i.natureza_juridica, i.sigla_prestador,
       t.DFE0001 AS pop, t.GTA0001, t.GTA0002, t.GTA0003,
       t.GTA1001, t.GTA1009, t.GTA1203, t.GTA1207, t.GTA1211,
       i.IAG0001, i.IAG1003, i.IAG2013, i.IAG2015,
       f.GFI2024
FROM 'data/processed/sinisa_pr_2024_agua_indicadores.parquet' i
JOIN 'data/processed/sinisa_pr_2024_agua_info_tecnica.parquet' t USING (id_municipio)
JOIN 'data/processed/sinisa_pr_2024_agua_info_financeira.parquet' f USING (id_municipio);

CREATE OR REPLACE VIEW es AS
SELECT t.id_municipio, t.natureza_juridica AS natureza_esgoto, t.sigla_prestador AS sigla_esgoto,
       t.GTE0001, t.GTE0002, t.GTE1013, t.GTE1014,
       i.IES0001, i.IES0007, i.IES2003,
       f.GFI2124
FROM 'data/processed/sinisa_pr_2024_esgoto_info_tecnica.parquet' t
LEFT JOIN 'data/processed/sinisa_pr_2024_esgoto_indicadores.parquet' i USING (id_municipio)
LEFT JOIN 'data/processed/sinisa_pr_2024_esgoto_info_financeira.parquet' f USING (id_municipio);

-- Base única: um município por linha, todos os 397 com dados de água
CREATE OR REPLACE TABLE base AS
SELECT ag.*, es.natureza_esgoto, es.sigla_esgoto,
       coalesce(es.GTE0001, 0) + coalesce(es.GTE0002, 0) AS pop_esgoto,
       es.GTE1013, es.GTE1014, es.IES0001, es.IES0007, es.IES2003, es.GFI2124,
       (ag.GTA1001 + ag.GTA1009 - ag.GTA1207 - ag.GTA1211 - ag.GTA1203) AS vol_perdido,
       CASE WHEN es.IES0001 IS NULL OR es.IES0001 = 0 THEN 'sem rede de esgoto informada'
            WHEN es.IES0001 < 50 THEN '0-50%'
            WHEN es.IES0001 < 90 THEN '50-90%'
            ELSE '90% ou mais' END AS faixa_esgoto,
       CASE WHEN ag.pop < 20000 THEN '1) até 20 mil'
            WHEN ag.pop < 100000 THEN '2) 20 a 100 mil'
            ELSE '3) mais de 100 mil' END AS porte,
       CASE WHEN ag.sigla_prestador = 'SANEPAR' THEN 'Sanepar'
            WHEN ag.natureza_juridica = 'Autarquia' THEN 'Autarquia (SAAE/SAMAE)'
            ELSE 'Outros' END AS grupo
FROM ag LEFT JOIN es USING (id_municipio);

-- ---------------------------------------------
-- A) Panorama: PR inteiro x Brasil x os 7 do ranking
-- ---------------------------------------------
WITH pr AS (
    SELECT 'PR - todos os municípios (397)' AS recorte,
           100.0 * sum(GTA0001 + GTA0002) / sum(pop)                       AS atend_agua,
           100.0 * sum(pop_esgoto) / sum(pop)                              AS atend_esgoto,
           100.0 * sum(coalesce(GTE1014, 0) + coalesce(GTE1013, 0))
                 / sum(GTA1211)                                            AS trat_esgoto,
           100.0 * sum(vol_perdido) / sum(GTA1001 + GTA1009 - GTA1203)               AS perdas_distrib,
           sum(vol_perdido) / sum(GTA0003) * 1000000 / 365                 AS perdas_ligacao,
           sum(coalesce(GFI2024, 0) + coalesce(GFI2124, 0)) / sum(pop)     AS invest_hab_2024
    FROM base
),
sete AS (
    SELECT 'PR - 7 municípios do ranking',
           100.0 * sum(GTA0001 + GTA0002) / sum(pop),
           100.0 * sum(pop_esgoto) / sum(pop),
           100.0 * sum(coalesce(GTE1014, 0) + coalesce(GTE1013, 0)) / sum(GTA1211),
           100.0 * sum(vol_perdido) / sum(GTA1001 + GTA1009 - GTA1203),
           sum(vol_perdido) / sum(GTA0003) * 1000000 / 365,
           sum(coalesce(GFI2024, 0) + coalesce(GFI2124, 0)) / sum(pop)
    FROM base
    WHERE id_municipio IN ('4108304','4115200','4125506','4119905','4113700','4106902','4104808')
),
resto AS (
    SELECT 'PR - demais 390 municípios',
           100.0 * sum(GTA0001 + GTA0002) / sum(pop),
           100.0 * sum(pop_esgoto) / sum(pop),
           100.0 * sum(coalesce(GTE1014, 0) + coalesce(GTE1013, 0)) / sum(GTA1211),
           100.0 * sum(vol_perdido) / sum(GTA1001 + GTA1009 - GTA1203),
           sum(vol_perdido) / sum(GTA0003) * 1000000 / 365,
           sum(coalesce(GFI2024, 0) + coalesce(GFI2124, 0)) / sum(pop)
    FROM base
    WHERE id_municipio NOT IN ('4108304','4115200','4125506','4119905','4113700','4106902','4104808')
),
br AS (
    SELECT 'Brasil (Trata Brasil, Quadro 1)', 84.1, 56.7, 51.8, 39.5, 349.1, 137.02
)
SELECT recorte,
       round(atend_agua, 1)      AS "água total %",
       round(atend_esgoto, 1)    AS "esgoto total %",
       round(trat_esgoto, 1)     AS "tratamento %",
       round(perdas_distrib, 1)  AS "perdas distrib. %",
       round(perdas_ligacao, 0)  AS "perdas L/lig/dia",
       round(invest_hab_2024, 0) AS "invest. R$/hab"
FROM (SELECT * FROM pr UNION ALL SELECT * FROM sete UNION ALL SELECT * FROM resto
      UNION ALL SELECT * FROM br);

-- ---------------------------------------------
-- B) Pergunta 2: quem está longe dos 90% de esgoto
-- ---------------------------------------------
SELECT faixa_esgoto,
       count(*)                          AS municipios,
       sum(pop)                          AS populacao,
       round(100.0 * sum(pop) / sum(sum(pop)) OVER (), 1) AS "% pop. PR"
FROM base
GROUP BY faixa_esgoto
ORDER BY faixa_esgoto;

-- Maiores municípios abaixo de 90% (onde está o maior número de pessoas sem rede)
SELECT municipio, pop, sigla_esgoto, round(IES0001, 1) AS IES0001,
       round(pop * (90 - coalesce(IES0001, 0)) / 100) AS "pessoas p/ chegar a 90%"
FROM base
WHERE coalesce(IES0001, 0) < 90
ORDER BY "pessoas p/ chegar a 90%" DESC
LIMIT 10;

-- ---------------------------------------------
-- C) Pergunta 3: Sanepar x autarquias, por porte do município
-- ---------------------------------------------
SELECT grupo, porte,
       count(*)                                              AS municipios,
       round(100.0 * sum(pop_esgoto) / sum(pop), 1)          AS "esgoto total % (pond.)",
       round(median(coalesce(IES0001, 0)), 1)                AS "esgoto % (mediana, sem rede = 0)",
       round(100.0 * sum(vol_perdido) / sum(GTA1001 + GTA1009 - GTA1203), 1) AS "perdas % (pond.)",
       round(median(IAG2013), 1)                             AS "perdas % (mediana)",
       round(median(IAG1003), 1)                             AS "hidrometração % (mediana)",
       round(sum(coalesce(GFI2024, 0) + coalesce(GFI2124, 0)) / sum(pop), 0) AS "invest. R$/hab"
FROM base
GROUP BY grupo, porte
ORDER BY grupo, porte;

-- ---------------------------------------------
-- D) Metas do ranking aplicadas ao PR inteiro
-- ---------------------------------------------
SELECT count(*)                                                  AS municipios,
       count(*) FILTER (WHERE IAG0001 >= 99)                     AS "água >= 99%",
       count(*) FILTER (WHERE IES0001 >= 90)                     AS "esgoto >= 90%",
       count(*) FILTER (WHERE IES2003 >= 80)                     AS "tratamento >= 80%",
       count(*) FILTER (WHERE IAG2013 <= 25)                     AS "perdas <= 25%",
       count(*) FILTER (WHERE IAG2015 <= 216)                    AS "perdas <= 216 L/lig/dia",
       count(*) FILTER (WHERE (coalesce(GFI2024, 0) + coalesce(GFI2124, 0)) / pop >= 225)
                                                                 AS "invest. >= R$ 225/hab"
FROM base;
