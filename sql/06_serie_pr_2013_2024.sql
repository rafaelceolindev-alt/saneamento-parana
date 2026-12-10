-- =============================================
-- 06_serie_pr_2013_2024.sql
-- O que faz: Monta a série anual do Paraná (agregado estadual) para as perguntas 1 e 4:
--            atendimento de água e esgoto, tratamento e perdas, de 2013 a 2022 (SNIS)
--            mais 2024 (SINISA). Grava a tabela em data/processed/serie_pr.parquet.
-- Agregação (igual à do Trata Brasil):
--   atendimento = soma da população atendida / soma da população total dos municípios
--                 com água (município sem rede de esgoto entra com zero);
--   tratamento  = soma do esgoto tratado (+ exportado p/ tratamento no SINISA) /
--                 soma da água consumida;
--   perdas      = volume perdido / volume disponibilizado, descontando a água exportada
--                 (a transferência entre municípios do PR se anula na soma).
-- População total no SNIS: a tabela da Base dos Dados não traz POP_TOT; ela é obtida de
--   populacao_atendida_agua / IN055 (indice_atendimento_total_agua), que tem o POP_TOT
--   no denominador. Municípios com IN055 = 0 ou nulo ficam sem população (1 caso em 2012).
-- Fórmulas do SNIS conferidas contra os índices publicados, município a município:
--   IN049 perdas = (AG006 + AG018 - AG010 - AG024) / (AG006 + AG018 - AG024): 100% iguais
--   IN046 trat.  = (ES006 + ES015) / (AG010 - AG019): iguais em 99% dos casos
--   No SNIS o volume consumido (AG010) INCLUI a água exportada (AG019). Por isso, no
--   agregado estadual, o volume perdido é produzido + importado - consumido - serviço
--   (sem descontar a exportação de novo), e o tratamento divide pelo consumido - exportado.
--   Isso importa a partir de 2017, quando a Sanepar passou a informar as transferências
--   entre Curitiba, Pinhais e São José dos Pinhais (cerca de 185 milhões de m³/ano).
-- ATENÇÃO, quebras de série entre 2022 e 2024 (ver sql/04 e README):
--   - água total: o SINISA conta só a rede pública (cai ~10 pontos na mediana);
--   - perdas: o SINISA desconta o volume "autorizado não faturado" (GTA1207) e não
--     desconta o volume de serviço (AG024) do denominador. Os conceitos não são idênticos.
-- =============================================

CREATE OR REPLACE TABLE snis_mun AS
SELECT ano, id_municipio,
       sum(populacao_atendida_agua)                                   AS pop_agua,
       sum(coalesce(populacao_atentida_esgoto, 0))                    AS pop_esgoto,
       max(populacao_atendida_agua * 100.0
           / nullif(indice_atendimento_total_agua, 0))                AS pop_total,
       sum(coalesce(volume_esgoto_tratado, 0)
           + coalesce(volume_esgoto_bruto_exportado_tratamento_importador, 0)) AS esg_tratado,
       sum(volume_agua_consumido)                                     AS agua_consumida,
       sum(volume_agua_produzido)                                     AS produzido,
       sum(coalesce(volume_agua_tratada_importado, 0))                AS importado,
       sum(coalesce(volume_agua_tratada_exportado, 0))                AS exportado,
       sum(coalesce(volume_servico_agua, 0))                          AS servico
FROM 'data/processed/snis_pr.parquet'
WHERE ano BETWEEN 2013 AND 2022
GROUP BY ano, id_municipio;

CREATE OR REPLACE TABLE serie_pr AS
SELECT ano, 'SNIS' AS fonte,
       count(*)                                                       AS municipios,
       round(sum(pop_total))                                          AS pop_total,
       round(100 * sum(pop_agua) / sum(pop_total), 2)                 AS atend_agua,
       round(100 * sum(pop_esgoto) / sum(pop_total), 2)               AS atend_esgoto,
       round(100 * sum(esg_tratado) / sum(agua_consumida - exportado), 2) AS tratamento,
       round(sum(produzido + importado - exportado), 0)               AS vol_disponivel_mil_m3,
       round(sum(produzido + importado - agua_consumida - servico), 0) AS vol_perdido_mil_m3,
       round(100 * sum(produzido + importado - agua_consumida - servico)
                 / sum(produzido + importado - exportado - servico), 2) AS perdas
FROM snis_mun
WHERE pop_total IS NOT NULL
GROUP BY ano
UNION ALL
SELECT 2024, 'SINISA',
       count(*),
       sum(a.DFE0001),
       round(100 * sum(a.GTA0001 + a.GTA0002) / sum(a.DFE0001), 2),
       round(100 * sum(coalesce(e.GTE0001, 0) + coalesce(e.GTE0002, 0)) / sum(a.DFE0001), 2),
       round(100 * sum(coalesce(e.GTE1014, 0) + coalesce(e.GTE1013, 0)) / sum(a.GTA1211), 2),
       round(sum(a.GTA1001 + a.GTA1009 - a.GTA1203), 0),
       round(sum(a.GTA1001 + a.GTA1009 - a.GTA1207 - a.GTA1211 - a.GTA1203), 0),
       round(100 * sum(a.GTA1001 + a.GTA1009 - a.GTA1207 - a.GTA1211 - a.GTA1203)
                 / sum(a.GTA1001 + a.GTA1009 - a.GTA1203), 2)
FROM 'data/processed/sinisa_pr_2024_agua_info_tecnica.parquet' a
LEFT JOIN 'data/processed/sinisa_pr_2024_esgoto_info_tecnica.parquet' e USING (id_municipio)
ORDER BY ano;

SELECT * FROM serie_pr;

COPY serie_pr TO 'data/processed/serie_pr.parquet' (FORMAT parquet);
