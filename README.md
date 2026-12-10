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
