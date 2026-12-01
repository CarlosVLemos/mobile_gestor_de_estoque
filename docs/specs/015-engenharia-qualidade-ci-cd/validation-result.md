# Validation Result — Spec 015

Status: `NOT_RUN` | Verdict: não emitido

## Environment
Não definido. Registrar SHA, versão Flutter/Dart, runner/aparelho, ambiente API e execução autorizada.

## Results
| ID | Result | Evidence |
| --- | --- | --- |
| QA-015-* | NOT_RUN | Matriz planejada em test.md; nenhum teste executado nesta preparação. |

## Commands/tools used
Nenhuma execução Flutter/Dart, CI, build, deploy ou escrita remota neste pacote. Preenchimento futuro apenas com evidência real.

## Residual risks
- Runner Linux pode divergir da referência Windows; baseline precisa aprovação visual.
- Proteção de branch pode depender do plano; não declarar ativada sem evidência.
- Dependências de ações e scanner precisam verificação na implementação.

Allowed result: PASS | FAIL | BLOCKED | NOT_RUN.

## Inventário inicial do gate

Base de integração: `dev` em `805873f6832c33a7213ceaaf52500c544a7829e4`.
O levantamento usa os resultados já coletados nos PRs e a árvore Git da
base. A matriz QA-015 continua `NOT_RUN`.

| Área | Evidência | Pendência para o contrato |
| --- | --- | --- |
| Workflows | A árvore de `dev` não contém arquivos em `.github/`. | Definir runner, gatilhos e nomes dos checks antes de criar workflows. |
| Proteção de branches | A consulta de regras de `dev` à API retornou HTTP 403. | Confirmar as regras e os recursos do plano no GitHub. |
| SDK e dependências | A revisão `924134a44c` da `.metadata` corresponde a Flutter 3.44.1 com Dart 3.12.1, usados nas validações dos PRs. A instalação com `--enforce-lockfile` passou. | Validar a instalação no runner e fixar essa versão no CI. |
| Formatação | O formatador sinalizou 57 de 210 arquivos no PR #21, que mantém os arquivos Dart da base. | Definir a regularização da base antes de exigir formatação na árvore inteira. |
| Goldens | O PR #21 reproduziu 18 divergências no Linux. Após atualizar as duas referências do catálogo no #24 (`c092896`), os dois testes do catálogo passaram e as outras 16 divergências persistiram. A Spec 014 registra a validação histórica em Windows. | Definir a plataforma de referência e revisar as diferenças visuais antes de atualizar os baselines do conjunto completo. |

Começar com dois níveis propostos no contrato: validação rápida para push e
gate completo para PR. Antes do freeze, resolver a plataforma dos goldens, a
regularização da formatação e a disponibilidade de checks obrigatórios. A
execução dos novos gates será registrada por SHA na seção do piloto.


## Piloto 015C

A aprovação do usuário habilitou o workflow candidato no PR #28. O contrato
fixa Windows Server 2022 para a suíte visual e Ubuntu 24.04 para os demais
checks. O workflow mantém as comparações golden e disponibiliza as diferenças
como artefatos. O resultado histórico no Windows não estabelece que o runner
hospedado reproduz as imagens.

- Sintaxe e expressões do workflow: `actionlint 1.7.11` passou.
- Execução no GitHub Actions, comparação visual no runner, codegen, APK,
  proteção de branches e scanner de dependências: evidência pendente.
- Um check vermelho continua vermelho. A instalação dos checks como
  obrigatórios e o aceite da Spec 015 dependem da validação do piloto.

## Continuação do gate 015C

Na revisão de 30/11/2026, `dev` em `941cb8f` já inclui o piloto
do PR #28. Os runs públicos 46395500349, 46394393406 e 46394255267
apareciam concluídos com sucesso no histórico do workflow. Esses runs
não constituem QA do SHA deste recorte.

- REQ-015-05: o template de PR registra escopo, riscos, evidência por SHA,
  dependências e recuperação.
- REQ-015-07: Dependabot semanal para GitHub Actions deduplica o trabalho
  de abrir revisões de versão, incluindo ações pinadas por SHA. A configuração
  entra em vigor quando estiver no branch padrão. A cobertura de CVEs do
  `pubspec.lock` e a proteção obrigatória de branches seguem pendentes.
- QA deste recorte: `NOT_RUN`. Conferir o template em um novo PR e a
  leitura de `.github/dependabot.yml` no GitHub após a integração.
