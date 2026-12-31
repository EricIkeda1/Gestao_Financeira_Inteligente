# Cria a chave que assina o app. Rode uma vez só, no PowerShell, na pasta do projeto:
#   powershell -ExecutionPolicy Bypass -File ferramentas\criar_chave.ps1
# A chave fica na sua pasta de usuário, fora do projeto. Nunca envie esse arquivo ao GitHub.
$ErrorActionPreference = 'Stop'
$chave = Join-Path $HOME 'gestao-financeira-chave.jks'

$opcoes = @()
if ($env:JAVA_HOME) { $opcoes += Join-Path $env:JAVA_HOME 'bin\keytool.exe' }
$opcoes += "$env:ProgramFiles\Android\Android Studio\jbr\bin\keytool.exe"
$opcoes += "$env:LOCALAPPDATA\Programs\Android Studio\jbr\bin\keytool.exe"
$noCaminho = Get-Command keytool -ErrorAction SilentlyContinue
if ($noCaminho) { $opcoes += $noCaminho.Source }
$keytool = $opcoes | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $keytool) { throw 'Não achei o keytool. Ele vem com o Android Studio ou com o Java (JDK).' }

if (Test-Path $chave) {
    Write-Host "A chave já existe em $chave. Vou usar essa mesma."
} else {
    Write-Host 'Crie uma senha (6 letras ou mais) e guarde bem. Ela não aparece enquanto você digita.'
    & $keytool -genkeypair -storetype PKCS12 -keystore $chave -alias gestao -keyalg RSA -keysize 4096 -validity 10000 -dname 'CN=EricIkeda1, C=BR'
    if ($LASTEXITCODE -ne 0) { throw 'A chave não foi criada. Rode de novo.' }
}

[Convert]::ToBase64String([IO.File]::ReadAllBytes($chave)) | Set-Clipboard
Write-Host ''
Write-Host 'Pronto! A chave foi copiada. No GitHub, crie os dois secrets:'
Write-Host '  ANDROID_CHAVE_BASE64  ->  cole com Ctrl+V'
Write-Host '  ANDROID_CHAVE_SENHA   ->  a senha que você criou'
Write-Host ''
Write-Host "Guarde uma cópia de $chave em um lugar seguro, como um pen drive."
