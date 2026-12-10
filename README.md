# Banco do SNIS - Perguntas de Trabalho

A seguir, estão perguntas-chave sobre o banco do SNIS que vamos utilizar no projeto:

1. No ritmo atual o Paraná consegue chegar a meta até 2033?
2. Quais municípios do Paraná estão mais distantes da meta de 90% de atendimento de esgoto que o Marco Legal exige até 2033?
3. Municípios atendidos pela Sanepar têm desempenho diferente dos atendidos por autarquias municipais (SAMAE/SAAE) em perdas, hidrometração e esgoto?
4. Qual a evolução do volume perdido vs o produzido nos últimos 10 anos e a perspectiva para 2033?
5. Qual o investimento por habitante entre 2013 e 2022?




## Dados

| Arquivo | Origem | Anos |
|---|---|---|
| `data/processed/snis_pr.parquet` | SNIS via Base dos Dados (`sql/01_carga.sql`) | 1995–2022 |
| `data/processed/sinisa_pr_2024_*.parquet` | SINISA 2025, Base Municipal, Ministério das Cidades (`scripts/02_carga_sinisa.py`) | 2024 |
| `data/processed/sinisa_dicionario_2024.csv` | código SINISA → descrição e unidade | — |
| `data/processed/trata_brasil_ranking2026_pr.csv` | Quadro 32 do Ranking do Saneamento 2026 (GO Associados / Instituto Trata Brasil), 7 municípios do PR | 2024 |

Os arquivos brutos ficam em `data/raw/` (fora do git). Para refazer a carga do SINISA, baixe
`SINISA_Resultados_Ref2024.zip` e `SINISA_ESGOTO_Planilhas_2024.zip` da página
"Resultados SINISA 2025" no gov.br e descompacte em `data/raw/sinisa_2024/`.

O SNIS terminou em 2022. O SINISA começou em 2023, e a edição de 2025 tem 2024 como ano de referência.
O Trata Brasil chama essa mesma edição de "SINISA 2024", pelo ano dos dados.

## Validação e continuidade da série

- `sql/03_validacao_trata_brasil.sql`: os 5 indicadores do ranking (IAG0001, IES0001, IES2003,
  IAG2013, IAG2015) calculados na nossa base batem **exatamente** com os publicados pelo Trata Brasil
  nos 7 municípios do PR (35 de 35 valores).
- `sql/04_continuidade_snis_sinisa.sql`: compara SNIS 2022 com SINISA 2024 nos municípios do PR.
  - **Atendimento total de água (IN055 → IAG0001) tem quebra de série.** A mediana cai cerca de 11 pontos
    e 224 de 397 municípios variam mais de 10 pontos. O atendimento urbano (IN023 → IAG0002, comparado
    com 2021) não mostra o mesmo salto: mediana 0 e 20 municípios acima de 10 pontos. Segundo o estudo do
    Trata Brasil, o SINISA conta só a rede pública, que em muitos municípios cobre apenas a área urbana.
    Logo, IAG0001 e IN055 **não podem ser emendados** sem ajuste.
  - Atendimento total de esgoto (IN056 → IES0001) é o mais estável (correlação de 0,96 e mediana da
    diferença de -0,4 ponto).
  - Perdas (IAG2013 e IAG2015) e tratamento (IES2003) mudam bastante em vários municípios
    (correlação entre 0,40 e 0,69). É preciso checar caso a caso antes de projetar tendência.
- Na base da Base dos Dados, o SNIS 2022 do PR **não tem** população urbana nem indicadores urbanos
  (colunas vazias em todos os municípios). Para indicadores urbanos, o último ano do SNIS disponível é 2021.
- Investimento: os valores anuais de Curitiba no Trata Brasil (Quadro 41) **não batem** com
  `investimento_total_prestador` da Base dos Dados, e a razão entre eles não é constante. Ainda não sei
  por quê. Isso precisa ser resolvido antes da pergunta 5.

## Paraná x Ranking do Trata Brasil 2026 (`sql/05_comparacao_trata_brasil.sql`)

Dados do SINISA (ano de ref. 2024). O cálculo segue a metodologia do ranking: municípios sem rede de esgoto
entram com zero, e as perdas descontam a água transferida entre municípios. Com essas regras, o PR bate com o
consolidado oficial do SINISA em água (89,5%), tratamento (77,6%) e perdas (33,4%).

| Recorte | Água total | Esgoto total | Tratamento | Perdas distrib. | Perdas L/lig/dia | Invest. R$/hab* |
|---|---|---|---|---|---|---|
| PR, 397 municípios | 89,5% | 76,5% | 77,6% | 33,4% | 227 | 167 |
| PR, 7 do ranking | 97,4% | 97,8% | 97,6% | 36,4% | 323 | 160 |
| PR, demais 390 | 85,1% | 64,7% | 63,8% | 31,1% | 180 | 171 |
| Brasil (ranking) | 84,1% | 56,7% | 51,8% | 39,5% | 349 | 137 |

\* Investimento: no PR, só o do prestador em 2024 (GFI2024 + GFI2124). No Brasil, o valor do ranking inclui
também município e estado, a preços de jun/2024. A comparação é aproximada.

- **Os 7 municípios do ranking não representam o estado.** No esgoto, ficam 33 pontos acima dos outros
  390 municípios. A boa posição do PR no ranking (6 dos 20 primeiros) reflete as cidades grandes.
- **Esgoto (pergunta 2):** 43 municípios atingem 90%, e eles concentram 50% da população. Outros 155
  municípios (7,8% da população) não informam rede de esgoto.
- **Perdas (pergunta 4):** a conclusão do ranking de que as perdas estão "muito acima de 25%" vale para o PR
  também (33,4%), embora o estado fique abaixo do Brasil. Nas 7 cidades grandes as perdas são maiores que no
  resto do estado.
- **Sanepar x autarquias (pergunta 3):** o ranking não ajuda aqui, porque os 7 municípios do PR são todos da
  Sanepar. O porte pesa mais que o prestador: nos dois grupos, o município típico com menos de 20 mil
  habitantes não tem rede de esgoto. As autarquias são poucas (41 municípios) e 10 delas declaram investimento
  zero em água. Comparar investimento entre os grupos não é confiável.
- **Água ≥ 99%:** só 22 municípios no total, mas 327 no urbano. É o mesmo efeito da rede pública urbana já
  visto na quebra de série.

## Perguntas 1 e 4: série 2013–2024 e projeção para 2033 (`sql/06`, `sql/07`)

Série estadual em `data/processed/serie_pr.parquet`. Os dados de 2013 a 2022 vêm do SNIS e os de 2024 do
SINISA. As fórmulas de agregação do SNIS foram conferidas contra os índices publicados. Um detalhe: no SNIS, o
volume consumido já inclui a água exportada, o que importa a partir de 2017, quando a Sanepar passou a
informar as transferências na região de Curitiba.

| Indicador | 2013 | 2022 | 2024 (SINISA) | Ritmo 2017–22 | 2033 no ritmo recente | Meta |
|---|---|---|---|---|---|---|
| Água total | 91,2% | 96,1% | 89,5%* | +0,46 p.p./ano | ~100% | 99% |
| Esgoto total | 60,1% | 76,4% | 76,5% | +1,34 p.p./ano | ~91,6% | 90% |
| Tratamento (esgoto tratado / água consumida) | 62,8% | 74,9% | 77,6% | +0,75 p.p./ano | ~83,3% | 90% |
| Perdas na distribuição | 33,4% | 35,1% | 33,4% | estável | ~34% | 25% |

\* Quebra de série: o SINISA conta só a rede pública.

- **Pergunta 1:** no ritmo do SNIS, a água chegaria a 99% por volta de 2028–2029. Pela régua do SINISA, ela
  está em 89,5% e precisaria crescer o dobro do ritmo histórico. O esgoto ficou praticamente parado entre 2022
  e 2024 (76,4% para 76,5%). A partir de 2024, chegar a 90% exige cerca de 1,4 p.p./ano, acima do ritmo
  recente (1,34). Ainda não separei quanto disso é a troca da estimativa de população do IBGE (11,44 mi para
  11,81 mi). O tratamento precisaria de cerca de 1,3 p.p./ano e vem crescendo 0,75.
- **Pergunta 4:** as perdas estão paradas em 33–35% há 10 anos. Como a produção cresceu, o volume perdido
  subiu de 256 para 315 milhões de m³/ano (+23%). Para chegar a 25% em 2033, seria preciso reduzir cerca de
  0,9 p.p. por ano, algo que não aconteceu em nenhum ano da série.
- Projeção por reta: é a leitura literal de "no ritmo atual". Para água e esgoto ela tende a ser otimista,
  porque o avanço desacelera perto de 100%.
