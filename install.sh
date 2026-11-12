#!/usr/bin/env bash
# Instala o time de agentes do Claude Code na configuração do usuário.
# Funciona em macOS, Linux, WSL e Git Bash. Veja: ./install.sh --ajuda
set -euo pipefail

MARCA_INICIO='<!-- claude-code-agentes:inicio -->'
MARCA_FIM='<!-- claude-code-agentes:fim -->'
AGENTES="leitor codigo redator engenheiro estrategista"

TMP_BLOCO=""
TMP_NOVO=""
limpar() {
  if [ -n "$TMP_BLOCO" ]; then rm -f "$TMP_BLOCO"; fi
  if [ -n "$TMP_NOVO" ]; then rm -f "$TMP_NOVO"; fi
}
trap limpar EXIT

uso() {
  cat <<'EOF'
Uso: install.sh [opções]

Instala o time de agentes do Claude Code: copia os agentes para a pasta
agents/ e insere o bloco de regras no CLAUDE.md da configuração do usuário.

Opções:
  --com-lembrete   também instala o hook UserPromptSubmit com o lembrete de
                   roteamento (hooks/ e settings.json; precisa de Python 3)
  --ajuda          mostra esta ajuda

Destino: $CLAUDE_CONFIG_DIR, se estiver definida; senão ~/.claude.
Arquivo que já existe e muda ganha backup <nome>.bak-AAAAMMDD-HHMMSS.
Rodar de novo é seguro: o que já está igual não é tocado.
EOF
}

erro() { printf 'Erro: %s\n' "$*" >&2; }
aviso() { printf 'Aviso: %s\n' "$*" >&2; }
die() { erro "$@"; exit 1; }

# --- Opções ---------------------------------------------------------------
COM_LEMBRETE=0
for arg in "$@"; do
  case "$arg" in
    --com-lembrete) COM_LEMBRETE=1 ;;
    --ajuda|-h|--help) uso; exit 0 ;;
    *) erro "opção desconhecida: $arg"; uso >&2; exit 2 ;;
  esac
done

# --- Origem e destino -----------------------------------------------------
ORIGEM="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || die "não consegui descobrir a pasta do script."

for nome in $AGENTES; do
  [ -f "$ORIGEM/agents/$nome.md" ] || die "arquivo de origem ausente: $ORIGEM/agents/$nome.md"
done
[ -f "$ORIGEM/claude/CLAUDE-agentes.md" ] || die "arquivo de origem ausente: $ORIGEM/claude/CLAUDE-agentes.md"
if [ "$COM_LEMBRETE" = 1 ] && [ ! -f "$ORIGEM/hooks/lembrete_roteamento.py" ]; then
  die "arquivo de origem ausente: $ORIGEM/hooks/lembrete_roteamento.py"
fi

if [ -n "${CLAUDE_CONFIG_DIR:-}" ]; then
  DESTINO="$CLAUDE_CONFIG_DIR"
elif [ -n "${HOME:-}" ]; then
  DESTINO="$HOME/.claude"
else
  die "não sei onde instalar: defina CLAUDE_CONFIG_DIR ou HOME."
fi
mkdir -p "$DESTINO" || die "não consegui criar a pasta de destino: $DESTINO (confira as permissões)."
DESTINO="$(cd "$DESTINO" && pwd)" || die "não consegui abrir a pasta de destino: $DESTINO"

TS="$(date +%Y%m%d-%H%M%S)"
BACKUPS=0
N_NOVOS=0
N_ATUALIZADOS=0
N_IGUAIS=0

# copiar ORIGEM DESTINO ROTULO: copia; se o destino existe e difere, faz backup antes.
# Deixa o resultado (instalado, atualizado ou igual) em RESULTADO.
copiar() {
  local src="$1" dst="$2" rotulo="$3"
  if [ -f "$dst" ]; then
    if cmp -s "$src" "$dst"; then
      RESULTADO=igual
      printf '  já igual:    %s\n' "$rotulo"
    else
      cp "$dst" "$dst.bak-$TS" || die "não consegui fazer backup de $dst."
      cp "$src" "$dst" || die "não consegui gravar $dst."
      BACKUPS=$((BACKUPS + 1))
      RESULTADO=atualizado
      printf '  atualizado:  %s (backup: %s)\n' "$rotulo" "${dst##*/}.bak-$TS"
    fi
  else
    cp "$src" "$dst" || die "não consegui gravar $dst."
    RESULTADO=instalado
    printf '  instalado:   %s\n' "$rotulo"
  fi
}

# --- CLAUDE.md: monta o resultado num temporário, sem tocar no destino ----
ALVO_MD="$DESTINO/CLAUDE.md"
MD_STATUS=""

montar_claude_md() {
  local conteudo linha l estado=0 ruim=0 n=0
  TMP_BLOCO="$(mktemp "${TMPDIR:-/tmp}/claude-agentes.XXXXXX")" || die "não consegui criar arquivo temporário."
  TMP_NOVO="$(mktemp "${TMPDIR:-/tmp}/claude-agentes.XXXXXX")" || die "não consegui criar arquivo temporário."
  conteudo="$(cat "$ORIGEM/claude/CLAUDE-agentes.md")" || die "não consegui ler $ORIGEM/claude/CLAUDE-agentes.md."
  {
    printf '%s\n' "$MARCA_INICIO"
    printf '%s\n' "$conteudo"
    printf '%s\n' "$MARCA_FIM"
  } > "$TMP_BLOCO"

  # Troca o que está entre os marcadores; sem marcadores, acrescenta no fim.
  # Laço em bash puro de propósito: o awk do Git Bash converte CRLF em LF no texto de fora.
  {
    if [ -f "$ALVO_MD" ]; then
      while IFS= read -r linha || [ -n "$linha" ]; do
        n=$((n + 1))
        l="${linha#"${linha%%[![:space:]]*}"}"
        l="${l%"${l##*[![:space:]]}"}"
        if [ "$estado" = 0 ] && [ "$l" = "$MARCA_INICIO" ]; then
          cat "$TMP_BLOCO"
          estado=1
          continue
        fi
        if [ "$estado" = 1 ]; then
          if [ "$l" = "$MARCA_FIM" ]; then estado=2; fi
          continue
        fi
        if [ "$estado" = 0 ] && [ "$l" = "$MARCA_FIM" ]; then ruim=1; fi
        printf '%s\n' "$linha"
      done < "$ALVO_MD"
    fi
    if [ "$estado" = 0 ] && [ "$ruim" = 0 ]; then
      if [ "$n" -gt 0 ]; then printf '\n'; fi
      cat "$TMP_BLOCO"
    fi
  } > "$TMP_NOVO"
  if [ "$estado" = 1 ] || [ "$ruim" = 1 ]; then
    die "marcadores incompletos em $ALVO_MD (falta o de início ou o de fim, ou estão fora de ordem). Corrija à mão e rode de novo; o CLAUDE.md não foi alterado."
  fi

  if [ ! -f "$ALVO_MD" ]; then
    MD_STATUS=criado
  elif cmp -s "$TMP_NOVO" "$ALVO_MD"; then
    MD_STATUS=igual
  elif grep -Fq "$MARCA_INICIO" "$ALVO_MD"; then
    MD_STATUS=atualizado
  else
    MD_STATUS=acrescentado
  fi
}

gravar_claude_md() {
  case "$MD_STATUS" in
    igual)
      printf '  já igual:    bloco de regras em %s\n' "$ALVO_MD"
      ;;
    criado)
      cat "$TMP_NOVO" > "$ALVO_MD" || die "não consegui gravar $ALVO_MD."
      printf '  criado:      %s (com o bloco de regras)\n' "$ALVO_MD"
      ;;
    *)
      cp "$ALVO_MD" "$ALVO_MD.bak-$TS" || die "não consegui fazer backup de $ALVO_MD."
      cat "$TMP_NOVO" > "$ALVO_MD" || die "não consegui gravar $ALVO_MD."
      BACKUPS=$((BACKUPS + 1))
      if [ "$MD_STATUS" = acrescentado ]; then
        printf '  acrescentado: bloco de regras no fim de %s (backup: CLAUDE.md.bak-%s)\n' "$ALVO_MD" "$TS"
      else
        printf '  atualizado:  bloco de regras em %s (backup: CLAUDE.md.bak-%s)\n' "$ALVO_MD" "$TS"
      fi
      ;;
  esac
}

# --- Lembrete de roteamento (opcional) ------------------------------------
LEMBRETE_STATUS="não pedido (use --com-lembrete)"
PY=""

achar_python() {
  local cand
  # $cand sem aspas de propósito: "py -3" são duas palavras.
  for cand in "python3" "python" "py -3"; do
    if $cand -c 'import sys, json; sys.exit(0 if sys.version_info >= (3, 4) else 1)' >/dev/null 2>&1; then
      PY="$cand"
      return 0
    fi
  done
  return 1
}

# No Git Bash o Python é o do Windows e precisa de caminho C:/...; nos demais, o caminho já serve.
caminho_nativo() {
  if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s\n' "$1"; fi
}

# Script Python (só ASCII) que acrescenta o hook em settings.json. Imprime: criado, atualizado ou ja.
codigo_python() {
  cat <<'PYEOF'
import io, json, os, shutil, sys
from collections import OrderedDict

caminho, interp, hook, ts = sys.argv[1:5]
marca = "lembrete_roteamento.py"
comando = '{0} "{1}"'.format(interp, hook)


def erro(msg):
    sys.stderr.write("Erro: " + msg + "\n")
    sys.exit(1)


dados = OrderedDict()
existia = os.path.isfile(caminho)
if existia:
    with io.open(caminho, "r", encoding="utf-8-sig") as f:
        texto = f.read()
    if texto.strip():
        try:
            dados = json.loads(texto, object_pairs_hook=OrderedDict)
        except ValueError as e:
            erro("settings.json nao e um JSON valido ({0}): {1}".format(e, caminho))
        if not isinstance(dados, dict):
            erro("settings.json nao tem um objeto JSON na raiz: " + caminho)

hooks = dados.get("hooks")
if hooks is None:
    hooks = OrderedDict()
    dados["hooks"] = hooks
elif not isinstance(hooks, dict):
    erro("a chave hooks de settings.json nao e um objeto: " + caminho)

lista = hooks.get("UserPromptSubmit")
if lista is None:
    lista = []
    hooks["UserPromptSubmit"] = lista
elif not isinstance(lista, list):
    erro("hooks.UserPromptSubmit de settings.json nao e uma lista: " + caminho)

for entrada in lista:
    if isinstance(entrada, dict) and isinstance(entrada.get("hooks"), list):
        for h in entrada["hooks"]:
            if isinstance(h, dict) and marca in str(h.get("command", "")):
                print("ja")
                sys.exit(0)

lista.append(OrderedDict([("hooks", [OrderedDict([
    ("type", "command"), ("command", comando), ("timeout", 5)])])]))

if existia:
    shutil.copyfile(caminho, caminho + ".bak-" + ts)
with io.open(caminho, "w", encoding="utf-8", newline="\n") as f:
    f.write(json.dumps(dados, indent=2, ensure_ascii=False) + "\n")
print("atualizado" if existia else "criado")
PYEOF
}

instalar_lembrete() {
  local hook_dst settings settings_nat hook_nat resultado
  if ! achar_python; then
    aviso "Python 3 não encontrado (procurei python3, python e py -3). O lembrete de roteamento NÃO foi instalado; agentes e CLAUDE.md seguem instalados. Instale o Python 3 e rode de novo com --com-lembrete."
    LEMBRETE_STATUS="pulado (sem Python 3)"
    return 0
  fi
  mkdir -p "$DESTINO/hooks" || die "não consegui criar $DESTINO/hooks."
  hook_dst="$DESTINO/hooks/lembrete_roteamento.py"
  copiar "$ORIGEM/hooks/lembrete_roteamento.py" "$hook_dst" "hooks/lembrete_roteamento.py"

  settings="$DESTINO/settings.json"
  settings_nat="$(caminho_nativo "$settings")" || die "não consegui converter o caminho de $settings."
  hook_nat="$(caminho_nativo "$hook_dst")" || die "não consegui converter o caminho de $hook_dst."
  resultado="$(codigo_python | $PY -I - "$settings_nat" "$PY" "$hook_nat" "$TS" | tr -d '\r')" \
    || die "não consegui atualizar $settings (o hook foi copiado, mas não registrado). Corrija o settings.json e rode de novo com --com-lembrete."
  case "$resultado" in
    criado)
      LEMBRETE_STATUS="registrado em $settings (arquivo criado)"
      printf '  criado:      %s (hook UserPromptSubmit registrado)\n' "$settings"
      ;;
    atualizado)
      BACKUPS=$((BACKUPS + 1))
      LEMBRETE_STATUS="registrado em $settings"
      printf '  atualizado:  %s (hook UserPromptSubmit acrescentado; backup: settings.json.bak-%s)\n' "$settings" "$TS"
      ;;
    ja)
      LEMBRETE_STATUS="já estava registrado em $settings"
      printf '  já igual:    hook UserPromptSubmit em %s\n' "$settings"
      ;;
    *)
      die "resposta inesperada ao atualizar $settings: $resultado"
      ;;
  esac
}

# --- Execução ---------------------------------------------------------------
printf 'Instalando o time de agentes do Claude Code\n'
printf '  origem:  %s\n' "$ORIGEM"
printf '  destino: %s\n\n' "$DESTINO"

montar_claude_md

printf 'Agentes (%s/agents):\n' "$DESTINO"
mkdir -p "$DESTINO/agents" || die "não consegui criar $DESTINO/agents (confira as permissões)."
for nome in $AGENTES; do
  copiar "$ORIGEM/agents/$nome.md" "$DESTINO/agents/$nome.md" "agents/$nome.md"
  case "$RESULTADO" in
    instalado) N_NOVOS=$((N_NOVOS + 1)) ;;
    atualizado) N_ATUALIZADOS=$((N_ATUALIZADOS + 1)) ;;
    *) N_IGUAIS=$((N_IGUAIS + 1)) ;;
  esac
done

printf '\nCLAUDE.md:\n'
gravar_claude_md

if [ "$COM_LEMBRETE" = 1 ]; then
  printf '\nLembrete de roteamento:\n'
  instalar_lembrete
fi

printf '\nResumo\n'
printf '  Agentes:   %s em %s/agents (%s novos, %s atualizados, %s já iguais)\n' "$((N_NOVOS + N_ATUALIZADOS + N_IGUAIS))" "$DESTINO" "$N_NOVOS" "$N_ATUALIZADOS" "$N_IGUAIS"
printf '  CLAUDE.md: bloco de regras %s em %s\n' "$MD_STATUS" "$ALVO_MD"
printf '  Lembrete:  %s\n' "$LEMBRETE_STATUS"
printf '  Backups:   %s\n' "$BACKUPS"
printf '\nAbra o Claude Code e rode /agents para conferir.\n'
