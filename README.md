# Time de agentes para o Claude Code

Cinco subagentes e um bloco de regras para o `CLAUDE.md` que fazem o Claude Code dividir o trabalho pelo **tipo de entrega**: cada tarefa vai para o modelo mais barato que faz aquela entrega bem, e o modelo mais caro só entra quando o problema pede.

| Entrega | Agente | Modelo | Esforço | Preço (entrada / saída, US$ por milhão de tokens) |
|---|---|---|---|---|
| Leitura mecânica: localizar, extrair, contar, resumir arquivo grande ou log | `leitor` | Haiku 5.5 | medium | 0,10 / 0,50 |
| Código e configuração: script, página, teste, correção, settings | `codigo` | Sonnet 5.6 | high | 2 / 10 |
| Texto final: documento, e-mail, relatório, descrição de PR | `redator` | Opus 5.6 | medium | 4 / 20 |
| Engenharia difícil: refatoração grande, bug difícil, mudança em vários módulos | `engenheiro` | Opus 5.6 | high | 4 / 20 |
| Raciocínio difícil: plano ambíguo, diagnóstico travado, desenho arriscado, recomendação com número | `estrategista` | Fable 5.2 | high | 8 / 40 |

A sessão principal (a conversa com você) é quem orquestra: classifica a entrega, chama o agente certo, revisa o resultado pelo diff e só então entrega.

> **Atualizado em 21/12/2026** para o Opus 5.6 e o Sonnet 5.6, lançados nesse dia. O que mudou e por quê está em [Por que os modelos 5.6](#por-que-os-modelos-56). Eles pedem o Claude Code 2.1.354 ou mais novo.

## Custo-benefício em uma tela

**Em uso real** (três semanas, de 21/10 a 12/11/2026, 48.689 respostas de modelo, ainda com os modelos 5.5 e o `engenheiro` no Fable 5.2): o trabalho feito pelos subagentes custou **66% menos** do que custaria no Fable 5.2 e **43% menos** do que no Opus 5.5. Somando a sessão principal, o total ficou **47% abaixo** de rodar tudo no Fable 5.2 e **12% abaixo** de rodar tudo no Opus 5.5. A conta está em [Medição real](#medição-real).

- **Leitura no `leitor` em vez de na sessão:** 97,5% mais barata por token do que no Opus 5.6 e 98,75% mais barata do que no Fable 5.2. Num log de 120 mil tokens, a conta completa fica cerca de 98% menor (exemplo detalhado abaixo).
- **Código de rotina no `codigo` em vez do Opus 5.6:** metade do preço por token. Em vez do Fable 5.2: um quarto.
- **Texto e engenharia difícil no Opus 5.6 em vez do Fable 5.2:** metade do preço por token.
- **Fable 5.2 só por critério:** ele custa o dobro do Opus. Entra só no `estrategista`, quando o problema é de raciocínio difícil, nunca como padrão.

## Por que é desse jeito

**1. O preço por token varia 80 vezes entre os modelos, e a maior parte do trabalho não precisa do mais caro.** O Fable 5.2 cobra US$ 8 por milhão de tokens de entrada; o Haiku 5.5 cobra US$ 0,10. Achar onde uma função é chamada, contar linhas de um CSV ou resumir um log não exige raciocínio de ponta, exige atenção. Pagar Fable para isso é como chamar o arquiteto para carregar caixa.

**2. Cada tipo de entrega tem um modelo que faz bem pelo menor preço.**
- Leitura mecânica pede exatidão, não julgamento: Haiku 5.5, proibido de opinar.
- Código de rotina é onde o Sonnet 5.6 rende, em `high`. Em `xhigh` ele já custa mais por tarefa que o Opus 5.6 em `medium` e acerta menos (números [abaixo](#por-que-os-modelos-56)).
- Texto que sai em seu nome (e-mail, relatório, PR) precisa de julgamento sobre o que dizer e como: Opus 5.6.
- Código difícil de verdade (bug que ninguém acha, refatoração em vários módulos) também é do Opus 5.6, em `high`: no mesmo teste de código, passa o Fable 5.2 e custa menos.
- Raciocínio difícil (plano ambíguo, desenho arriscado) vai ao Fable 5.2, em `high`, para ter um segundo modelo olhando o problema. Acima de `high` o ganho dele é irregular.

**3. O que a sessão lê volta em toda requisição.** No Claude Code, cada chamada de ferramenta é uma nova requisição, e tudo o que já está no contexto é reenviado (do cache, mas é cobrado). Se a sessão abre um log de 120 mil tokens, ela paga por esses 120 mil tokens de novo em cada passo seguinte. Quando o `leitor` lê e devolve um resumo de mil tokens, o contexto da sessão fica magro: mais barato, mais rápido e com menos risco de compactação perder o fio.

**4. Quem escreve não revisa.** O agente entrega; a sessão confere contra o pedido, pelo diff, com teste rodado. Relatório de agente não é prova. Código passa ainda pela skill `code-review` antes de ser dado por pronto.

**5. A escada sobe por evidência, não por palpite.** O `codigo` tenta; se a revisão reprovar, ele recebe a correção pontual e tenta de novo. Depois de duas rodadas sem fechar, o trabalho sobe para o `engenheiro` (Opus 5.6). Assim o modelo caro só aparece quando o barato mostrou que não dá conta.

**6. A sessão pula o agente do próprio modelo.** Numa sessão Opus 5.6, a própria sessão escreve o texto e faz a engenharia difícil (chamar o `redator` ou o `engenheiro`, que também são Opus, só pagaria um contexto a mais). Numa sessão Sonnet, ela mesma escreve o código. Numa sessão Fable, ela vira só planejadora e revisora e delega todo o resto, porque cada token produzido por ela custa o máximo.

## Por que os modelos 5.6

Em 21/12/2026 saíram o Opus 5.6 e o Sonnet 5.6, pelo mesmo preço por token dos 5.5. Refiz a comparação e três agentes mudaram:

| Agente | Antes | Agora |
|---|---|---|
| `redator` | Opus 5.5, medium | Opus 5.6, medium |
| `codigo` | Sonnet 5.5, xhigh | Sonnet 5.6, high |
| `engenheiro` | Fable 5.2, high | Opus 5.6, high |

**Código.** Nota e custo médio por tarefa no FrontierCode 2.0, da Cognition, que usa tarefas tiradas de repositórios abertos (dados do gráfico no [anúncio da Anthropic](https://www.anthropic.com/claude-opus-5-6-and-sonnet-5-6)):

| Configuração | Nota | Custo por tarefa |
|---|---|---|
| Sonnet 5.5 xhigh (`codigo` antes) | 36,5% | US$ 2,31 |
| **Sonnet 5.6 high (`codigo` agora)** | **49,5%** | **US$ 0,96** |
| Sonnet 5.6 xhigh | 52,1% | US$ 1,61 |
| Opus 5.6 medium | 56,0% | US$ 1,35 |
| **Opus 5.6 high (`engenheiro` agora)** | **55,7%** | **US$ 1,82** |
| Fable 5.2 high (`engenheiro` antes) | 46,2% | US$ 6,72 |

O Opus 5.6 quase não muda de nota entre os níveis de esforço nesse teste. O `engenheiro` fica em `high` porque no índice geral da Artificial Analysis, do mesmo anúncio, `high` marca 61 contra 59 em `medium`.

**Texto.** Fiz um teste cego pequeno: dois pedidos fictícios com armadilhas, três repetições por modelo. Os 6 textos do Opus 5.5 tiveram alguma falha (resposta enterrada no fim, promessa que ninguém deu, divergência de número sem aviso); os 6 do Opus 5.6 em `medium`, nenhuma.

**Ressalvas:**
- O teste de texto é pequeno, e quem avaliou foi uma sessão do próprio Opus 5.6.
- No GDPval-AA v2.1, que compara trabalhos de escritório, o Opus 5.6 ficou abaixo do 5.5 (1766 contra 1866 pontos, no esforço máximo, segundo o [relatório técnico](https://www.anthropic.com/document/claude-opus-5-6-sonnet-5-6-system-card)). Se os seus textos piorarem, volte o `redator` para `claude-opus-5-5`.
- Manter o `estrategista` no Fable 5.2 é escolha, não medida: a sessão costuma rodar em Opus, e o Fable traz um segundo modelo para o problema. Só pela nota geral, seria o Opus 5.6.

## Quanto economiza

### Preço oficial por token

| Modelo | Entrada | Saída | Leitura de cache | Entrada e saída comparadas ao Fable 5.2 |
|---|---|---|---|---|
| Fable 5.2 | US$ 8 | US$ 40 | US$ 0,20 | 100% |
| Opus 5.6 | US$ 4 | US$ 20 | US$ 0,20 | 50% |
| Sonnet 5.6 | US$ 2 | US$ 10 | US$ 0,10 | 25% |
| Haiku 5.5 | US$ 0,10 | US$ 0,50 | | 1,25% |

Valores por milhão de tokens, preço de lista da API. O Haiku 5.5 tem esse preço para prompts de até 100 mil tokens; acima disso passa a US$ 0,50 / US$ 2,50 (5 vezes mais), e por isso as regras mandam dividir leituras maiores que isso. O Opus 5.5 e o Sonnet 5.5 custam o mesmo que os 5.6. Repare que Fable 5.2 e Opus 5.6 cobram o mesmo pela leitura de cache: a diferença entre os dois está no que é novo (entrada nova e saída), não no contexto que já está em cache.

### Medição real

Medido no meu próprio uso, de 21/10 a 12/11/2026, com estas regras já valendo e os modelos daquela época: `codigo` no Sonnet 5.5, `redator` no Opus 5.5, `engenheiro` e `estrategista` no Fable 5.2. Ainda não medi com os 5.6. Um script leu as transcrições locais do Claude Code (`~/.claude/projects`), somou os tokens de cada resposta por modelo (entrada, saída, gravação e leitura de cache) e aplicou o preço de lista. Depois reprecificou exatamente os mesmos tokens como se tudo tivesse rodado no Fable 5.2 ou no Opus 5.5.

| Parte do trabalho | Modelo | Respostas | Economia contra tudo no Opus 5.5 | Economia contra tudo no Fable 5.2 |
|---|---|---|---|---|
| Leitura | Haiku 5.5 | 3.341 | 92% | 96% |
| Código | Sonnet 5.5 | 21.935 | 50% | 69% |
| Texto | Opus 5.5 | 7.985 | 0% | 41% |
| Engenharia e raciocínio difíceis | Fable 5.2 | 515 | custou 60% a mais | 0% |
| **Todos os subagentes** | | **33.890** | **43%** | **66%** |
| **Total, com a sessão principal** | | **48.689** | **12%** | **47%** |

Como ler a tabela:
- Os subagentes geraram 70% das respostas e ficaram com 36% do custo. A sessão principal, que rodou quase sempre no Opus 5.5 (e algumas vezes no Fable), ficou com os outros 64%, porque é ela que carrega o contexto mais longo e o relê a cada passo.
- O Fable apareceu em menos de 2% das respostas dos subagentes. É o efeito da regra "só por critério": o modelo mais caro entra pouco e onde faz diferença.
- A economia contra "tudo no Opus 5.5" no total é menor (12%) porque a sessão principal já era Opus. O número que mostra a distribuição funcionando é o dos subagentes: 43%.
- A conta reprecifica os mesmos tokens; ela não tenta simular como a sessão teria trabalhado sem os agentes (lendo os arquivos ela mesma, por exemplo), o que mudaria a contagem. Para isso serve o exemplo abaixo.
- As linhas mostram o modelo, não o agente: entram ali também outros subagentes que rodam nos mesmos modelos, mas a maior parte vem dos cinco agentes deste repositório.

### Exemplo: ler um log de 120 mil tokens

Sessão em Opus 5.6 que precisa de uma informação dentro de um log de 120 mil tokens e ainda vai fazer mais 50 requisições até terminar a tarefa.

| | A sessão lê o log | O `leitor` lê e devolve um resumo de 1 mil tokens |
|---|---|---|
| Leitura do log | 120 mil tokens gravados no cache a US$ 5/M: US$ 0,60 | 120 mil tokens no Haiku em duas chamadas de 60 mil, a US$ 0,10/M: US$ 0,012 |
| Custo fixo do agente | | prompt de sistema e ferramentas do subagente, cerca de 120 mil tokens no total a US$ 0,10/M: US$ 0,012 |
| As 50 requisições seguintes | 50 × 120 mil tokens de cache a US$ 0,20/M: US$ 1,20 | 50 × 1 mil tokens de cache a US$ 0,20/M: US$ 0,01 |
| **Total** | **US$ 1,80** | **cerca de US$ 0,04 (98% menos)** |

Os números são uma estimativa com as premissas da tabela. A ordem de grandeza não muda com elas: o log entra uma vez no modelo de US$ 0,10 em vez de entrar 51 vezes no contexto da sessão.

### Onde não compensa

Delegar tem custo fixo. Cada subagente começa do zero, com o próprio prompt de sistema, e precisa ler o que o briefing aponta. Para pergunta curta, edição de uma linha, busca com `Grep` ou comando avulso, esse custo passa da economia, e por isso as regras deixam essas tarefas com a sessão. O cache também é por modelo: o que está em cache na sessão não serve para o agente.

## Os agentes

Os arquivos ficam em [`agents/`](agents/). Cada um define nome, descrição (que o Claude usa para decidir quando chamar), modelo, esforço, ferramentas permitidas e as regras de trabalho.

### `leitor` (Haiku 5.5, esforço medium)
**O que faz:** leitura mecânica. Localiza arquivos, extrai trechos, conta, lista, resume arquivo grande ou log, responde "onde está X" e "o que diz Y".
**O que não faz:** não opina, não recomenda, não decide, não altera arquivo, não executa script. Se a pergunta pede julgamento, ele devolve "fora da leitura" naquela parte.
**Como entrega:** fatos com origem (`caminho:linha` ou URL), em lista ou tabela. Resultado com mais de 40 linhas vai para um arquivo, e a sessão recebe só o caminho e um resumo, para o conteúdo bruto não entrar no contexto dela.
**Ferramentas:** Read, Grep, Glob, Bash (só comandos de leitura), WebFetch e Write (só para gravar o resultado).

### `codigo` (Sonnet 5.6, esforço high)
**O que faz:** escreve e corrige código e configuração: script, página, gerador, teste, correção em repositório, settings.
**Como trabalha:** só a tarefa e os arquivos do briefing, imitando o estilo do código em volta. Roda a suíte de teste e copia o resultado real. Em correção de bug, mostra que o teste falha sem a correção e passa com ela.
**Onde para:** não commita, não empurra, não abre PR sem ordem explícita. Não mexe em segredo ou credencial. Migração de banco, deploy, contrato de API e o que chega ao cliente voltam como plano, sem executar. Achado de segurança é relatado, não corrigido.
**Ferramentas:** Read, Grep, Glob, Edit, Write, Bash, NotebookEdit, WebFetch, Skill.

### `redator` (Opus 5.6, esforço medium)
**O que faz:** texto que é entrega final: documento, e-mail, comentário, issue, relatório, análise, plano escrito, briefing longo, descrição de PR, mensagem de commit.
**Regras do texto:** não inventa fato, número, data ou nome; o que falta vira `[CONFERIR: ...]`. Escreve na sua voz, sem citar IA no texto que sai em seu nome, sem travessão, sem os vícios típicos de texto gerado ("mergulhar", "crucial", "robusto", regra de três automática).
**O que não faz:** não envia, não publica, não comenta. Só redige; a sessão decide se e quando sai.
**Ferramentas:** Read, Grep, Glob, Write, Edit, WebFetch, WebSearch.

### `engenheiro` (Opus 5.6, esforço high)
**O que faz:** engenharia difícil e escreve o código: refatoração grande, bug difícil, mudança em vários arquivos ou módulos, e a correção que o `codigo` não fechou em duas rodadas.
**Como trabalha:** entende antes de mudar, reproduz o bug antes de corrigir, parte das tentativas anteriores do `codigo` e diz por que não fecharam. Entrega a causa em até 5 linhas, os arquivos mudados e o resultado real dos testes.
**Quando chamar:** só pelos critérios acima. Custa o dobro do `codigo` por token, então nunca é o padrão. Em sessão Opus 5.6, só para o que roda em paralelo ou não cabe na conversa.
**Ferramentas:** as mesmas do `codigo`.

### `estrategista` (Fable 5.2, esforço high)
**O que faz:** raciocínio difícil, sem produzir a entrega final: plano de trabalho grande ou ambíguo (quebrado em entregas, com o agente de cada uma), diagnóstico que não fechou em duas rodadas, desenho de mudança arriscada (migração, contrato de API, isolamento entre clientes), revisão de diff de alto risco e recomendação com número.
**Como trabalha:** só leitura. Separa o que verificou (com `caminho:linha` ou comando e resultado) do que é inferência. Entrega a conclusão primeiro, depois o porquê, os riscos e as decisões que são suas.
**Quando não chamar:** numa sessão que já roda no Fable, porque ela mesma faz esse papel.
**Ferramentas:** Read, Grep, Glob, Bash, WebFetch, WebSearch.

## Como o Claude orquestra

```mermaid
flowchart TD
    U["Pedido do usuário"] --> S{"Sessão principal classifica a entrega"}
    S -->|"conversa, resposta curta, edição de uma linha"| P["A própria sessão faz"]
    S -->|"leitura grande e mecânica"| L["leitor · Haiku 5.5"]
    S -->|"código e configuração"| C["codigo · Sonnet 5.6"]
    S -->|"texto final"| R["redator · Opus 5.6"]
    S -->|"código difícil"| E["engenheiro · Opus 5.6"]
    S -->|"raciocínio difícil"| X["estrategista · Fable 5.2"]
    L -->|"fatos com caminho:linha"| S
    X -->|"parecer ou plano"| S
    C --> V{"Revisão da sessão: pedido, diff, teste, code-review"}
    R --> V
    E --> V
    V -->|"reprovado: correção pontual, até 2 rodadas"| C
    V -->|"não fechou em 2 rodadas"| E
    V -->|"aprovado"| F["Entrega ao usuário"]
```

1. **Classifica a entrega.** A pergunta é "qual é a forma final do que vou entregar?": fato lido, código, texto, código difícil ou raciocínio difícil. Tarefa pequena fica com a sessão.
2. **Escreve o briefing.** O subagente não vê a conversa, então o briefing traz objetivo, caminhos exatos, restrições, critério de pronto e formato de saída. A sessão aponta (caminhos e linhas achados com `Glob` e `Grep`); quem lê é o agente.
3. **Chama sem trocar o modelo.** Nunca passa `model` nem esforço na chamada: os dois vêm do arquivo do agente. Nunca usa `fork`, que herdaria o modelo da sessão.
4. **Paraleliza o que é independente.** Um agente por entrega coerente (não por arquivo); entregas que não mexem nos mesmos arquivos vão na mesma mensagem.
5. **Revisa.** Contra o pedido, pelo diff, com evidência: teste rodado, comando executado, skill `code-review` sobre o diff de todo código. Diff de alto risco (segurança, dinheiro, dados de cliente) também passa pelo `estrategista`.
6. **Devolve ou escala.** Reprovado volta ao mesmo agente com a correção pontual, no máximo duas vezes. Depois disso, a sessão corrige o resto, passa ao `engenheiro` ou diz o que ficou de fora.
7. **Conta o que fez.** Uma linha ao delegar ("scripts de instalação para o `codigo`") e, no fim, o que a revisão achou.

### O papel da sessão muda com o modelo dela

| Sessão | O que ela mesma faz | O que delega |
|---|---|---|
| Fable 5.x | Planeja, orquestra e revisa. Não produz o artefato final. | Texto ao `redator`, código ao `codigo` (o difícil ao `engenheiro`), leitura ao `leitor`. Nunca chama o `estrategista`, porque já é ela. |
| Opus 5.6 | Escreve o texto, faz a engenharia difícil e os scripts descartáveis de medição. | Código de rotina ao `codigo`, leitura ao `leitor`, raciocínio difícil ao `estrategista`. Ao `engenheiro`, só a engenharia paralela ou que não cabe na conversa. |
| Sonnet 5.6 | Escreve o código. | O resto segue a tabela. |

### Lembrete a cada prompt (opcional)

O hook [`hooks/lembrete_roteamento.py`](hooks/lembrete_roteamento.py) roda no evento `UserPromptSubmit` e acrescenta ao contexto uma linha fixa com o roteamento. Em conversa longa, as instruções do `CLAUDE.md` ficam lá no começo do contexto; o lembrete mantém a regra perto da mensagem atual. Ele não lê o seu prompt e, se der qualquer erro, sai sem saída para nunca travar o envio.

## Instalação

**Requisitos:** Claude Code (terminal, app de desktop ou extensão de IDE) na versão 2.1.354 ou mais nova (`claude --version` mostra a sua), com acesso aos modelos usados. Python 3 só para o lembrete opcional.

A instalação faz três coisas: copia os cinco agentes para `~/.claude/agents/`, acrescenta o bloco de regras ao seu `~/.claude/CLAUDE.md` entre os marcadores `<!-- claude-code-agentes:inicio -->` e `<!-- claude-code-agentes:fim -->` (sem tocar no resto do arquivo) e, se você pedir, registra o lembrete em `~/.claude/settings.json`. Arquivos que já existem e seriam alterados ganham uma cópia `.bak-<data>` antes. Rodar de novo não duplica nada. Se a variável `CLAUDE_CONFIG_DIR` estiver definida, a instalação usa essa pasta no lugar de `~/.claude`.

### macOS, Linux, WSL ou Git Bash

```bash
git clone https://github.com/thiago163000-max/claude-code-agentes.git
cd claude-code-agentes
bash install.sh
```

Com o lembrete a cada prompt:

```bash
bash install.sh --com-lembrete
```

### Windows (PowerShell)

```powershell
git clone https://github.com/thiago163000-max/claude-code-agentes.git
cd claude-code-agentes
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

Com o lembrete a cada prompt:

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1 -ComLembrete
```

### Sem git

Baixe o [ZIP do repositório](https://github.com/thiago163000-max/claude-code-agentes/archive/refs/heads/main.zip), extraia e rode o script da sua plataforma de dentro da pasta extraída.

### Manual

1. Copie os cinco arquivos de [`agents/`](agents/) para `~/.claude/agents/` (no Windows, `%USERPROFILE%\.claude\agents\`).
2. Cole o conteúdo de [`claude/CLAUDE-agentes.md`](claude/CLAUDE-agentes.md) no fim de `~/.claude/CLAUDE.md` (crie o arquivo se não existir).
3. Opcional, o lembrete: copie [`hooks/lembrete_roteamento.py`](hooks/lembrete_roteamento.py) para `~/.claude/hooks/` e acrescente em `~/.claude/settings.json`:

```json
{
  "hooks": {
    "UserPromptSubmit": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "python3 \"/caminho/absoluto/para/.claude/hooks/lembrete_roteamento.py\"",
            "timeout": 5
          }
        ]
      }
    ]
  }
}
```

No Windows, troque `python3` por `python` e use barras normais no caminho (`C:/Users/voce/.claude/hooks/lembrete_roteamento.py`). Se o seu `settings.json` já tem uma chave `hooks`, junte a entrada à lista existente em vez de criar outra.

### Só num projeto

Para valer só num repositório, copie os agentes para `.claude/agents/` dentro do projeto e o bloco de regras para o `CLAUDE.md` da raiz do projeto. Os scripts instalam na configuração global; essa variante é manual.

### Conferir

Abra o Claude Code e rode `/agents`: os cinco aparecem na lista. Para ver o roteamento funcionando, peça algo como "conte quantas linhas tem cada arquivo .md desta pasta e me diga o maior": a leitura deve ir para o `leitor`, e a sessão avisa em uma linha que delegou.

### Atualizar

```bash
git pull
```

Depois rode o script de instalação de novo. Ele troca os agentes e o bloco entre os marcadores pela versão nova.

### Desinstalar

1. Apague `leitor.md`, `codigo.md`, `redator.md`, `engenheiro.md` e `estrategista.md` de `~/.claude/agents/`.
2. No `~/.claude/CLAUDE.md`, apague tudo entre `<!-- claude-code-agentes:inicio -->` e `<!-- claude-code-agentes:fim -->`, incluindo os marcadores.
3. Se instalou o lembrete, tire do `~/.claude/settings.json` a entrada que chama `lembrete_roteamento.py` e apague o arquivo de `~/.claude/hooks/`.

## Personalizar

- **Sem acesso ao Fable 5.2:** troque `model: claude-fable-5-2` por `model: claude-opus-5-6` no `estrategista`. Ele continua útil como segunda opinião com contexto limpo.
- **Retenção de dados:** o Opus 5.6 e o Fable 5.2 exigem que a Anthropic guarde os dados por 30 dias, salvo organização elegível à retenção zero ([documentação](https://platform.claude.com/docs/en/manage-claude/api-and-data-retention)). Se isso não serve para você, use `claude-opus-5-5` no `redator`, no `engenheiro` e no `estrategista`.
- **Outro modelo ou esforço:** mude `model:` e `effort:` no topo do arquivo do agente. Não passe modelo nem esforço na hora de chamar o agente; a regra existe para o arquivo ser a única fonte.
- **Ferramentas de MCP:** se você usa um servidor MCP (um índice de código, o seu gerenciador de tarefas), acrescente as ferramentas dele na linha `tools:` do agente que deve usá-las.
- **Estilo do texto:** as regras de escrita do `redator` (sem travessão, sem citar IA no texto que sai) são as minhas. Ajuste ao seu gosto.

## Perguntas frequentes

**Uso plano de assinatura, não API. Isso serve para mim?**
Serve. Os valores aqui usam o preço da API, mas os modelos maiores também consomem o limite de uso mais rápido, então a mesma distribuição rende mais trabalho dentro do limite.

**Por que o texto vai para o Opus e não para o Sonnet, que é mais barato?**
Texto que sai em seu nome (e-mail, relatório, descrição de PR) é lido por gente e erra de um jeito que teste não pega: tom, o que dizer, o que omitir. É onde pagar o dobro do Sonnet compensa. Código tem teste e revisão pelo diff para pegar o erro, e por isso fica no Sonnet.

**Por que o `codigo` roda em `high` e não em `xhigh`?**
Com o Sonnet 5.5, `xhigh` compensava. Com o Sonnet 5.6, não: em `xhigh` ele custa US$ 1,61 por tarefa no FrontierCode 2.0 e acerta 52,1%, enquanto o Opus 5.6 em `medium` custa US$ 1,35 e acerta 56,0%. O que o `codigo` não fecha em `high` rende mais no `engenheiro`.

**Delegar não deixa tudo mais lento?**
Em tarefa pequena, sim, e por isso ela fica com a sessão. Em tarefa grande, entregas independentes rodam em paralelo, e o contexto magro da sessão deixa cada passo dela mais rápido.

## Licença

[MIT](LICENSE).
