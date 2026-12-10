-- =============================================
-- 07_projecoes_2033.sql
-- O que faz: Perguntas 1 e 4. Ajusta uma reta (mínimos quadrados) à série estadual do
--            SNIS e projeta para 2033. Usa duas janelas: 2013-2022 (10 anos) e 2017-2022
--            (ritmo recente). Também confere se o valor do SINISA 2024 cai perto da reta,
--            o que indica se dá para usar o SINISA como continuação.
-- Entrada: data/processed/serie_pr.parquet (sql/06)
-- Metas: água 99% e esgoto 90% até 31/12/2033 (Lei 14.026/2020);
--        perdas 25% (limite da Portaria 490/2021, como citado pelo Trata Brasil).
-- Limitações: reta é a hipótese mais simples ("no ritmo atual"). Atendimento tende a
--   desacelerar perto de 100%, então a reta é otimista para água e esgoto.
-- =============================================

CREATE OR REPLACE VIEW s AS
SELECT * FROM 'data/processed/serie_pr.parquet' WHERE fonte = 'SNIS';

CREATE OR REPLACE VIEW longo AS
SELECT ano, 'água total' AS indicador, atend_agua AS valor, 99.0 AS meta FROM s
UNION ALL SELECT ano, 'esgoto total', atend_esgoto, 90.0 FROM s
UNION ALL SELECT ano, 'tratamento', tratamento, 90.0 FROM s
UNION ALL SELECT ano, 'perdas', perdas, 25.0 FROM s;

CREATE OR REPLACE TABLE projecoes AS
WITH janelas AS (
    SELECT '2013-2022' AS janela, 2013 AS ini UNION ALL SELECT '2017-2022', 2017
),
fit AS (
    SELECT j.janela, l.indicador, any_value(l.meta) AS meta,
           regr_slope(l.valor, l.ano)     AS ritmo_ano,
           regr_intercept(l.valor, l.ano) AS intercepto,
           regr_r2(l.valor, l.ano)        AS r2
    FROM longo l JOIN janelas j ON l.ano BETWEEN j.ini AND 2022
    GROUP BY j.janela, l.indicador
)
SELECT f.indicador, f.janela,
       round(f.ritmo_ano, 2)                                  AS "pontos/ano",
       round(f.r2, 2)                                         AS r2,
       (SELECT round(valor, 1) FROM longo WHERE indicador = f.indicador AND ano = 2022) AS "2022 (SNIS)",
       round(f.intercepto + f.ritmo_ano * 2024, 1)            AS "2024 previsto",
       round(CASE f.indicador
                 WHEN 'água total'   THEN (SELECT atend_agua   FROM 'data/processed/serie_pr.parquet' WHERE ano = 2024)
                 WHEN 'esgoto total' THEN (SELECT atend_esgoto FROM 'data/processed/serie_pr.parquet' WHERE ano = 2024)
                 WHEN 'tratamento'   THEN (SELECT tratamento   FROM 'data/processed/serie_pr.parquet' WHERE ano = 2024)
                 WHEN 'perdas'       THEN (SELECT perdas       FROM 'data/processed/serie_pr.parquet' WHERE ano = 2024)
             END, 1)                                          AS "2024 SINISA",
       round(least(f.intercepto + f.ritmo_ano * 2033, 100), 1) AS "2033 projetado",
       f.meta,
       CASE WHEN f.indicador = 'perdas' THEN
                CASE WHEN f.ritmo_ano >= 0 THEN NULL
                     ELSE ceil((f.meta - f.intercepto) / f.ritmo_ano) END
            ELSE CASE WHEN f.ritmo_ano <= 0 THEN NULL
                      ELSE ceil((f.meta - f.intercepto) / f.ritmo_ano) END
       END                                                    AS "ano em que bate a meta"
FROM fit f
ORDER BY f.indicador, f.janela;

SELECT * FROM projecoes;

COPY projecoes TO 'data/processed/projecoes_2033.parquet' (FORMAT parquet);
