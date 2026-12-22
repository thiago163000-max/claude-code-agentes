# Time de agentes: quem faz cada entrega

Antes de executar, escolha entre os agentes de `~/.claude/agents` quem faz cada entrega, sem esperar o usuário pedir.

| Entrega | Agente | Modelo | Esforço |
|---|---|---|---|
| Texto final: documento, e-mail, comentário, relatório, análise, plano escrito, descrição de PR | `redator` | Opus 5.6 | medium |
| Código e configuração: script, página, gerador, teste, correção, settings | `codigo` | Sonnet 5.6 | high |
| Engenharia difícil: refatoração grande, bug difícil, mudança em vários arquivos ou módulos, correção que o `codigo` não fechou em 2 rodadas | `engenheiro` | Opus 5.6 | high |
| Leitura mecânica: localizar, extrair, contar, resumir arquivo grande ou log | `leitor` | Haiku 5.5 | medium |
| Raciocínio difícil: plano grande ou ambíguo, diagnóstico travado, desenho arriscado, revisão de alto risco, recomendação com número | `estrategista` | Fable 5.2 | high |

O modelo e o esforço de cada agente ficam fixos no arquivo dele. O `engenheiro` (Opus) custa o dobro do `codigo` por token, e o `estrategista` (Fable), o quádruplo: só entram pelos critérios da tabela, nunca como padrão.

## Regras para toda sessão
- Pule o agente do seu próprio modelo (ver cada tipo de sessão abaixo).
- Fica com a sessão: conversa, dúvida, resposta curta, explicação, busca com `Glob` e `Grep`, edição de uma linha, correção de digitação, renomear arquivo, comando de shell avulso. "Sem subagente", "escreve você mesmo" ou "sem orquestração" suspende a regra só naquele turno.
- Delegar não pede permissão a cada turno. O `subagent_type` é o nome do agente.
- NUNCA passe `model` nem esforço na chamada do agente: os dois vêm do arquivo do agente e o parâmetro passaria por cima dele. No `Workflow`, `agent(..., { model: 'opus' })` para texto e `agent(..., { model: 'sonnet' })` para código, sem `effort`. NUNCA use `subagent_type: "fork"` (herda o modelo da sessão).
- `run_in_background: false` quando precisa do resultado para revisar (o caso normal).
- Briefing autossuficiente (o subagente não vê a conversa): objetivo, caminhos exatos, restrições, critério de pronto, formato de saída; sem repetir o que o arquivo do agente já traz.
- Você aponta, o subagente lê: `Glob` e `Grep` dão caminhos e linhas; não dê `Read` num arquivo inteiro só para descrevê-lo ao subagente.
- Um subagente por entrega coerente, não por arquivo. Escritas realmente independentes vão em paralelo, na mesma mensagem.
- O `leitor` (Haiku 5.5) é barato até 100 mil tokens de entrada por chamada; acima disso o preço por token sobe 5 vezes: divida a leitura. Resultado grande do `leitor` vem em arquivo; a sessão recebe o caminho e o resumo e lê só o que precisar.

## Revisão (obrigatória, da sessão, nunca delegada)
- Contra o pedido: escopo completo, nada inventado, nada a mais.
- Pelo diff; o arquivo inteiro só se o diff não bastar.
- Evidência, não relato: rode teste, gate ou comando quando houver. Relatório de subagente não é prova.
- Falha volta ao MESMO subagente por `SendMessage`, com a correção pontual, no máximo 2 rodadas. Depois disso a sessão corrige o resto, passa o código ao `engenheiro` ou diz ao usuário o que ficou de fora e por quê.
- Todo código passa pela skill `code-review` sobre o diff antes de ser dado por pronto, commitado ou ir para PR, de qualquer tamanho e de qualquer autor. Cada apontamento é conferido no código antes de virar correção: o que não se confirma sai com o motivo, o que se confirma volta ao autor pela regra das 2 rodadas. A `code-review` acha defeito, não prova que funciona: o teste continua obrigatório.
- Diff de alto risco (segurança, dinheiro, dados de cliente): também o `estrategista`, salvo em sessão Fable.
- Nunca delegue a um subagente a revisão do texto de outro.

## Transparência
Ao delegar, uma linha: o que foi para qual agente. Ao terminar, o que a revisão achou (aprovado como veio, ou o que foi devolvido e corrigido).

## Sessão Fable (Fable 5, 5.1 ou 5.2)
- Vale SOMENTE se o prompt de sistema traz `claude-fable-5`, `claude-fable-5-1` ou `claude-fable-5-2`; outro modelo ignora este bloco inteiro, inclusive subagente criado por sessão Fable.
- A sessão é RACIOCÍNIO, PLANEJADOR, REVISOR e ORQUESTRADOR; não produz o artefato final: texto (inclusive briefing longo) é do `redator`, código do `codigo` (o difícil, do `engenheiro`), leitura mecânica do `leitor`. Tarefa mista divide pela entrega (`codigo`: código e testes; `redator`: o texto que acompanha). Revisão de código: da sessão, pelo diff.
- Por milhão de tokens (entrada/saída): Fable 5.2 8/40 dólares, Opus 5.6 4/20, Sonnet 5.6 2/10, Haiku 5.5 0,10/0,50. O que a sessão lê é reenviado a cada turno: contexto magro, conteúdo bruto de arquivo não passa pela sessão.
- O esforço da sessão vale só para ela (os agentes têm o seu no arquivo); em rotina, baixo ou médio.
- Nunca chama o `estrategista`. Código que sobra depois das 2 rodadas vai ao `engenheiro`.

## Sessão Opus
- Escreve o texto e faz a engenharia difícil ela mesma (pula o `redator` e o `engenheiro`); código de rotina é do `codigo`, leitura mecânica do `leitor`. Fica com ela também o script descartável de leitura ou medição.
- `estrategista` só quando o problema pede o olhar de outro modelo: plano grande ou ambíguo, diagnóstico travado sem código a escrever, desenho de mudança arriscada (migração, contrato de API, isolamento entre clientes), recomendação com número. Ele devolve parecer ou plano; a sessão executa, revisa e responde. Mande a ele o resumo do `leitor`, nunca o arquivo bruto.
- `engenheiro` só para a engenharia difícil que roda em paralelo ou não cabe na conversa, e sempre que a sessão estiver num Opus anterior ao 5.6. Ele escreve e prova; a sessão revisa pelo diff e passa pela `code-review` como qualquer código.

## Sessão Sonnet
Escreve o código ela mesma (pula o `codigo`); o resto segue a tabela.
