<#
.SYNOPSIS
Instala o time de agentes do Claude Code na configuração do usuário.

.DESCRIPTION
Funciona no Windows PowerShell 5.1 e no PowerShell 7. Veja: .\install.ps1 -Ajuda
Este arquivo precisa ficar salvo em UTF-8 com BOM, senão o PowerShell 5.1 lê os acentos errado.
#>
param(
    [switch]$ComLembrete,
    [switch]$Ajuda,
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$Resto
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0

$MarcaInicio = '<!-- claude-code-agentes:inicio -->'
$MarcaFim = '<!-- claude-code-agentes:fim -->'
$Agentes = @('leitor', 'codigo', 'redator', 'engenheiro', 'estrategista')
$Utf8 = New-Object System.Text.UTF8Encoding($false)
$Ts = Get-Date -Format 'yyyyMMdd-HHmmss'
$Backups = 0

function Texto-Uso {
@'
Uso: install.ps1 [-ComLembrete] [-Ajuda]

Instala o time de agentes do Claude Code: copia os agentes para a pasta
agents\ e insere o bloco de regras no CLAUDE.md da configuração do usuário.

Opções:
  -ComLembrete   também instala o hook UserPromptSubmit com o lembrete de
                 roteamento (hooks\ e settings.json; precisa de Python 3)
  -Ajuda         mostra esta ajuda

Destino: $env:CLAUDE_CONFIG_DIR, se estiver definida; senão $env:USERPROFILE\.claude.
Arquivo que já existe e muda ganha backup <nome>.bak-AAAAMMDD-HHMMSS.
Rodar de novo é seguro: o que já está igual não é tocado.

Se o PowerShell bloquear o script, rode:
  powershell -ExecutionPolicy Bypass -File .\install.ps1
'@
}

# Script Python (só ASCII) que acrescenta o hook em settings.json. Imprime: criado, atualizado ou ja.
$CodigoPython = @'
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
'@

function Criar-Pasta([string]$Caminho) {
    try { [void][System.IO.Directory]::CreateDirectory($Caminho) }
    catch { throw "não consegui criar a pasta $Caminho (confira as permissões): $($_.Exception.Message)" }
}

function Gravar-Texto([string]$Caminho, [string]$Texto) {
    try { [System.IO.File]::WriteAllText($Caminho, $Texto, $Utf8) }
    catch { throw "não consegui gravar $Caminho (confira as permissões): $($_.Exception.Message)" }
}

function Copiar-Seguro([string]$Src, [string]$Dst) {
    try { [System.IO.File]::Copy($Src, $Dst, $true) }
    catch { throw "não consegui gravar $Dst (confira as permissões): $($_.Exception.Message)" }
}

# Copia; se o destino existe e difere, faz backup antes. Devolve: instalado, atualizado ou igual.
function Copiar-Arquivo([string]$Src, [string]$Dst, [string]$Rotulo) {
    if (Test-Path -LiteralPath $Dst -PathType Leaf) {
        if ((Get-FileHash -LiteralPath $Src -Algorithm SHA256).Hash -eq (Get-FileHash -LiteralPath $Dst -Algorithm SHA256).Hash) {
            Write-Host ('  já igual:    {0}' -f $Rotulo)
            return 'igual'
        }
        $bak = $Dst + '.bak-' + $Ts
        Copiar-Seguro $Dst $bak
        Copiar-Seguro $Src $Dst
        $script:Backups++
        Write-Host ('  atualizado:  {0} (backup: {1})' -f $Rotulo, (Split-Path -Leaf $bak))
        return 'atualizado'
    }
    Copiar-Seguro $Src $Dst
    Write-Host ('  instalado:   {0}' -f $Rotulo)
    return 'instalado'
}

# Devolve o Python 3 que funciona ("python" ou "py -3"), ou $null. O stub da Microsoft Store não passa no teste.
function Achar-Python {
    foreach ($cand in @(@('python'), @('py', '-3'))) {
        $exe = $cand[0]
        if (-not (Get-Command $exe -ErrorAction SilentlyContinue)) { continue }
        $extra = @($cand | Select-Object -Skip 1)
        $ok = $false
        $antes = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            & $exe @extra -c 'import sys, json; sys.exit(0 if sys.version_info >= (3, 4) else 1)' *> $null
            $ok = ($LASTEXITCODE -eq 0)
        }
        catch { $ok = $false }
        finally { $ErrorActionPreference = $antes }
        if ($ok) { return ($cand -join ' ') }
    }
    return $null
}

function Instalar {
    $origem = $PSScriptRoot
    if (-not $origem) { throw 'não consegui descobrir a pasta do script.' }

    $fontesAgentes = @{}
    foreach ($nome in $Agentes) {
        $f = Join-Path (Join-Path $origem 'agents') ($nome + '.md')
        if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { throw "arquivo de origem ausente: $f" }
        $fontesAgentes[$nome] = $f
    }
    $fonteBloco = Join-Path (Join-Path $origem 'claude') 'CLAUDE-agentes.md'
    if (-not (Test-Path -LiteralPath $fonteBloco -PathType Leaf)) { throw "arquivo de origem ausente: $fonteBloco" }
    $fonteHook = Join-Path (Join-Path $origem 'hooks') 'lembrete_roteamento.py'
    if ($ComLembrete -and -not (Test-Path -LiteralPath $fonteHook -PathType Leaf)) { throw "arquivo de origem ausente: $fonteHook" }

    if ($env:CLAUDE_CONFIG_DIR) { $bruto = $env:CLAUDE_CONFIG_DIR }
    elseif ($env:USERPROFILE) { $bruto = Join-Path $env:USERPROFILE '.claude' }
    else { $bruto = Join-Path $HOME '.claude' }
    $destino = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($bruto)
    Criar-Pasta $destino

    Write-Host 'Instalando o time de agentes do Claude Code'
    Write-Host ('  origem:  {0}' -f $origem)
    Write-Host ('  destino: {0}' -f $destino)
    Write-Host ''

    # CLAUDE.md: monta o resultado na memória, sem tocar no destino. Marcadores incompletos param tudo aqui.
    $alvoMd = Join-Path $destino 'CLAUDE.md'
    $conteudo = ([System.IO.File]::ReadAllText($fonteBloco, $Utf8)).Replace("`r`n", "`n").TrimEnd("`n")
    $bloco = $MarcaInicio + "`n" + $conteudo + "`n" + $MarcaFim
    $mdExiste = Test-Path -LiteralPath $alvoMd -PathType Leaf
    $texto = ''
    if ($mdExiste) {
        # Decodificador estrito: byte inválido vira erro, não U+FFFD gravado em silêncio (BOM continua aceito).
        try { $texto = [System.IO.File]::ReadAllText($alvoMd, (New-Object System.Text.UTF8Encoding($false, $true))) }
        catch {
            $e = $_.Exception
            if ($e -is [System.Text.DecoderFallbackException] -or $e.InnerException -is [System.Text.DecoderFallbackException]) {
                throw "CLAUDE.md não está em UTF-8 ($alvoMd); salve-o em UTF-8 e rode de novo; nada foi alterado."
            }
            throw "não consegui ler $alvoMd`: $($e.Message)"
        }
    }
    $reIni = New-Object System.Text.RegularExpressions.Regex(('(?m)^[ \t]*' + [regex]::Escape($MarcaInicio) + '[ \t]*(?=\r?$)'))
    $reFim = New-Object System.Text.RegularExpressions.Regex(('(?m)^[ \t]*' + [regex]::Escape($MarcaFim) + '[ \t]*(?=\r?$)'))
    $mi = $reIni.Match($texto)
    $mf = $reFim.Match($texto)
    if ($mi.Success -and $mf.Success -and $mf.Index -gt $mi.Index) {
        $novo = $texto.Substring(0, $mi.Index) + $bloco + $texto.Substring($mf.Index + $mf.Length)
        $mdStatus = 'atualizado'
    }
    elseif (-not $mi.Success -and -not $mf.Success) {
        $novo = $texto
        if ($novo.Length -gt 0) {
            if (-not $novo.EndsWith("`n")) { $novo += "`n" }
            $novo += "`n"
        }
        $novo += $bloco + "`n"
        $mdStatus = 'acrescentado'
    }
    else {
        throw "marcadores incompletos em $alvoMd (falta o de início ou o de fim, ou estão fora de ordem). Corrija à mão e rode de novo; o CLAUDE.md não foi alterado."
    }
    if (-not $mdExiste) { $mdStatus = 'criado' }
    elseif ($novo -ceq $texto) { $mdStatus = 'igual' }

    # Agentes
    $pastaAgentes = Join-Path $destino 'agents'
    Write-Host ('Agentes ({0}):' -f $pastaAgentes)
    Criar-Pasta $pastaAgentes
    $nNovos = 0; $nAtualizados = 0; $nIguais = 0
    foreach ($nome in $Agentes) {
        $res = Copiar-Arquivo $fontesAgentes[$nome] (Join-Path $pastaAgentes ($nome + '.md')) ('agents/' + $nome + '.md')
        switch ($res) {
            'instalado' { $nNovos++ }
            'atualizado' { $nAtualizados++ }
            default { $nIguais++ }
        }
    }

    # CLAUDE.md
    Write-Host ''
    Write-Host 'CLAUDE.md:'
    switch ($mdStatus) {
        'igual' { Write-Host ('  já igual:    bloco de regras em {0}' -f $alvoMd) }
        'criado' {
            Gravar-Texto $alvoMd $novo
            Write-Host ('  criado:      {0} (com o bloco de regras)' -f $alvoMd)
        }
        default {
            Copiar-Seguro $alvoMd ($alvoMd + '.bak-' + $Ts)
            Gravar-Texto $alvoMd $novo
            $script:Backups++
            if ($mdStatus -eq 'acrescentado') {
                Write-Host ('  acrescentado: bloco de regras no fim de {0} (backup: CLAUDE.md.bak-{1})' -f $alvoMd, $Ts)
            }
            else {
                Write-Host ('  atualizado:  bloco de regras em {0} (backup: CLAUDE.md.bak-{1})' -f $alvoMd, $Ts)
            }
        }
    }

    # Lembrete de roteamento (opcional)
    $lembreteStatus = 'não pedido (use -ComLembrete)'
    if ($ComLembrete) {
        Write-Host ''
        Write-Host 'Lembrete de roteamento:'
        $interp = Achar-Python
        if (-not $interp) {
            [Console]::Error.WriteLine('Aviso: Python 3 não encontrado (procurei python e py -3). O lembrete de roteamento NÃO foi instalado; agentes e CLAUDE.md seguem instalados. Instale o Python 3 e rode de novo com -ComLembrete.')
            $lembreteStatus = 'pulado (sem Python 3)'
        }
        else {
            $pastaHooks = Join-Path $destino 'hooks'
            Criar-Pasta $pastaHooks
            $hookDst = Join-Path $pastaHooks 'lembrete_roteamento.py'
            [void](Copiar-Arquivo $fonteHook $hookDst 'hooks/lembrete_roteamento.py')

            $settings = Join-Path $destino 'settings.json'
            $partes = $interp -split ' '
            $exe = $partes[0]
            $extra = @($partes | Select-Object -Skip 1)
            $antes = $ErrorActionPreference
            $ErrorActionPreference = 'Continue'
            try {
                $saida = @($CodigoPython | & $exe @extra -I - $settings $interp $hookDst.Replace('\', '/') $Ts 2>&1)
                $rc = $LASTEXITCODE
            }
            finally { $ErrorActionPreference = $antes }
            if ($rc -ne 0) {
                $detalhe = ($saida | ForEach-Object { "$_" }) -join "`n"
                throw "não consegui atualizar $settings (o hook foi copiado, mas não registrado). Corrija o settings.json e rode de novo com -ComLembrete.`n$detalhe"
            }
            # Só vale linha de stdout exata; aviso do Python no stderr (ErrorRecord) é ignorado.
            $resultado = @($saida | Where-Object { $_ -is [string] -and @('criado', 'atualizado', 'ja') -contains $_.Trim() } | ForEach-Object { $_.Trim() }) | Select-Object -Last 1
            if (-not $resultado) { $resultado = ($saida | ForEach-Object { "$_" }) -join ' ' }
            switch ($resultado) {
                'criado' {
                    $lembreteStatus = 'registrado em ' + $settings + ' (arquivo criado)'
                    Write-Host ('  criado:      {0} (hook UserPromptSubmit registrado)' -f $settings)
                }
                'atualizado' {
                    $script:Backups++
                    $lembreteStatus = 'registrado em ' + $settings
                    Write-Host ('  atualizado:  {0} (hook UserPromptSubmit acrescentado; backup: settings.json.bak-{1})' -f $settings, $Ts)
                }
                'ja' {
                    $lembreteStatus = 'já estava registrado em ' + $settings
                    Write-Host ('  já igual:    hook UserPromptSubmit em {0}' -f $settings)
                }
                default { throw "resposta inesperada ao atualizar ${settings}: $resultado" }
            }
        }
    }

    Write-Host ''
    Write-Host 'Resumo'
    Write-Host ('  Agentes:   {0} em {1} ({2} novos, {3} atualizados, {4} já iguais)' -f ($nNovos + $nAtualizados + $nIguais), $pastaAgentes, $nNovos, $nAtualizados, $nIguais)
    Write-Host ('  CLAUDE.md: bloco de regras {0} em {1}' -f $mdStatus, $alvoMd)
    Write-Host ('  Lembrete:  {0}' -f $lembreteStatus)
    Write-Host ('  Backups:   {0}' -f $script:Backups)
    Write-Host ''
    Write-Host 'Abra o Claude Code e rode /agents para conferir.'
}

if ($Ajuda) {
    Write-Host (Texto-Uso)
    exit 0
}
if ($null -ne $Resto -and $Resto.Count -gt 0) {
    [Console]::Error.WriteLine('Erro: opção desconhecida: ' + ($Resto -join ' '))
    [Console]::Error.WriteLine((Texto-Uso))
    exit 2
}
try { Instalar }
catch {
    [Console]::Error.WriteLine('Erro: ' + $_.Exception.Message)
    exit 1
}
