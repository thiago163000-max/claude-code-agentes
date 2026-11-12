"""Lembrete de roteamento a cada prompt.

Hook UserPromptSubmit. Acrescenta ao contexto uma linha fixa lembrando qual
agente cuida de cada tipo de entrega (regra do CLAUDE.md global). Não lê o
prompt: o stdin é só consumido. Qualquer erro termina com código 0 e sem saída,
para nunca travar o envio do prompt.

Só `sys` é importado de propósito: nesta máquina `import json` custa ~170 ms
(arrasta o `re`), e o hook roda em todo prompt. O JSON é montado à mão, o que é
seguro porque o texto fixo não tem aspas, barra invertida nem caractere de controle.
"""
import sys

LEMBRETE = (
    "Roteamento (CLAUDE.md): texto final → redator · código e configuração → codigo · "
    "engenharia difícil → engenheiro · "
    "leitura mecânica → leitor · raciocínio difícil → estrategista. "
    "Pule o agente do seu próprio modelo; conversa e tarefa pequena ficam com a sessão."
)
SAIDA = (
    '{"hookSpecificOutput": {"hookEventName": "UserPromptSubmit", '
    '"additionalContext": "' + LEMBRETE + '"}}'
)


def main() -> None:
    try:
        # O conteúdo do stdin não importa; ler em bytes evita erro de decodificação.
        if not sys.stdin.isatty():
            sys.stdin.buffer.read()
    except Exception:
        pass
    try:
        # Bytes UTF-8 direto: não depende do console (cp1252/cp850) nem vira CRLF no Windows.
        sys.stdout.buffer.write((SAIDA + "\n").encode("utf-8"))
        sys.stdout.buffer.flush()
    except Exception:
        pass


if __name__ == "__main__":
    main()
    sys.exit(0)
