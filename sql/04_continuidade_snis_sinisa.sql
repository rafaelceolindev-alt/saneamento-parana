-- =============================================
-- 04_continuidade_snis_sinisa.sql
-- O que faz: Testa se dá para emendar a série do SNIS (até 2022) com o SINISA (2024)
--            nos municípios do PR, comparando os mesmos indicadores nos dois anos.
--            Mede a correlação entre os anos e conta saltos grandes, que indicam
--            quebra de série (ou mudança real, que precisa ser checada caso a caso).
-- Correspondência usada (Quadro 2 do Ranking do Saneamento 2026, Trata Brasil) e a
-- coluna equivalente na tabela da Base dos Dados (conferida com os valores de
-- Curitiba 2020-2022 publicados no mesmo estudo e, para IN046, recalculada a partir
-- dos volumes: esgoto tratado / água consumida):
--   IN055 atend. total água          -> IAG0001 | indice_atendimento_total_agua
--   IN056 atend. total esgoto        -> IES0001 | indice_atendimento_esgoto_agua
--   IN046 esgoto tratado/água consum.-> IES2003 | indice_esgotamento_agua_consumida
--   IN049 perdas na distribuição     -> IAG2013 | indice_perda_distribuicao_agua
--   IN051 perdas por ligação         -> IAG2015 | indice_perda_ligacao_agua
-- Atenção: no SNIS o id_municipio é inteiro; no SINISA gravamos como texto.
-- =============================================

-- SNIS 2022: um município pode ter mais de uma linha (prestadores diferentes).
-- Água: fica a linha com mais população atendida com água; esgoto: idem com esgoto.
CREATE OR REPLACE VIEW snis22_agua AS
SELECT CAST(id_municipio AS VARCHAR) AS id_municipio,
       indice_atendimento_total_agua  AS IAG0001,
       indice_perda_distribuicao_agua AS IAG2013,
       indice_perda_ligacao_agua      AS IAG2015
FROM 'data/processed/snis_pr.parquet'
WHERE ano = 2022
QUALIFY row_number() OVER (PARTITION BY id_municipio
                           ORDER BY populacao_atendida_agua DESC NULLS LAST) = 1;

CREATE OR REPLACE VIEW snis22_esgoto AS
SELECT CAST(id_municipio AS VARCHAR) AS id_municipio,
       indice_atendimento_esgoto_agua    AS IES0001,
       indice_esgotamento_agua_consumida AS IES2003
FROM 'data/processed/snis_pr.parquet'
WHERE ano = 2022
QUALIFY row_number() OVER (PARTITION BY id_municipio
                           ORDER BY populacao_atentida_esgoto DESC NULLS LAST) = 1;

CREATE OR REPLACE TABLE pares AS
WITH s24a AS (SELECT * FROM 'data/processed/sinisa_pr_2024_agua_indicadores.parquet'),
     s24e AS (SELECT * FROM 'data/processed/sinisa_pr_2024_esgoto_indicadores.parquet')
SELECT 'IAG0001' AS indicador, a.municipio, s.IAG0001 AS snis_2022, a.IAG0001 AS sinisa_2024
  FROM s24a a JOIN snis22_agua s USING (id_municipio)
UNION ALL
SELECT 'IAG2013', a.municipio, s.IAG2013, a.IAG2013 FROM s24a a JOIN snis22_agua s USING (id_municipio)
UNION ALL
SELECT 'IAG2015', a.municipio, s.IAG2015, a.IAG2015 FROM s24a a JOIN snis22_agua s USING (id_municipio)
UNION ALL
SELECT 'IES0001', e.municipio, s.IES0001, e.IES0001 FROM s24e e JOIN snis22_esgoto s USING (id_municipio)
UNION ALL
SELECT 'IES2003', e.municipio, s.IES2003, e.IES2003 FROM s24e e JOIN snis22_esgoto s USING (id_municipio);

-- Resumo por indicador (só pares com valor nos dois anos)
SELECT indicador,
       count(*)                                         AS municipios,
       round(corr(snis_2022, sinisa_2024), 3)           AS correlacao,
       round(median(sinisa_2024 - snis_2022), 2)        AS mediana_dif,
       round(avg(snis_2022), 2)                         AS media_snis_2022,
       round(avg(sinisa_2024), 2)                       AS media_sinisa_2024,
       -- salto "grande": > 10 pontos nos % ou > 50% de variação em L/lig/dia
       count(*) FILTER (WHERE CASE WHEN indicador = 'IAG2015'
                                   THEN abs(sinisa_2024 - snis_2022) > 0.5 * nullif(snis_2022, 0)
                                   ELSE abs(sinisa_2024 - snis_2022) > 10 END) AS saltos_grandes
FROM pares
WHERE snis_2022 IS NOT NULL AND sinisa_2024 IS NOT NULL
GROUP BY indicador
ORDER BY indicador;

-- Maiores saltos em perdas na distribuição (para checar caso a caso)
SELECT municipio, snis_2022, sinisa_2024, round(sinisa_2024 - snis_2022, 2) AS dif
FROM pares
WHERE indicador = 'IAG2013' AND snis_2022 IS NOT NULL AND sinisa_2024 IS NOT NULL
ORDER BY abs(sinisa_2024 - snis_2022) DESC
LIMIT 10;
