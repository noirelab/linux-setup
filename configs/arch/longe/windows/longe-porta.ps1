# Unica coisa que a chave do painel pode rodar no Windows (command= em administrators_authorized_keys).
# Fica em C:\ProgramData\ssh, onde so administrador grava. Compara o pedido inteiro, nunca o executa.
$sys = "$env:SystemRoot\System32"
switch -Exact -CaseSensitive ("$env:SSH_ORIGINAL_COMMAND") {
    'teste'     { 'longe ok'; exit 0 }
    'desligar'  { & "$sys\shutdown.exe" /s /t 1; exit $LASTEXITCODE }
    'reiniciar' { & "$sys\shutdown.exe" /r /t 1; exit $LASTEXITCODE }
    'windows'   {
        # Reiniciar cai no Linux; isto muda so o proximo boot.
        & "$sys\bcdedit.exe" /set '{fwbootmgr}' bootsequence '{bootmgr}'
        if ($LASTEXITCODE) { exit $LASTEXITCODE }
        & "$sys\shutdown.exe" /r /t 1; exit $LASTEXITCODE
    }
}
[Console]::Error.WriteLine('longe: pedido recusado')
exit 126
