#!/usr/bin/env bash
# Instala o APK no celular (virtual ou ligado por USB), abre e confere se o app
# continua aberto e se a notificação de versão nova aparece.
# O APK precisa ter um número de versão menor que o publicado. O segundo APK, feito
# de exportar_no_celular.dart, testa salvar e enviar os arquivos exportados.
set -euo pipefail
apk=$1
exportador=$2
app=br.com.ericikeda.gestao_financeira_inteligente

falhar() {
  echo "FALHOU: $1"
  adb logcat -d -b crash | tail -60
  adb logcat -d -s AvisoDeVersao flutter AndroidRuntime | tail -40
  adb shell dumpsys jobscheduler "$app" | head -40
  exit 1
}
aberto() {
  if ! adb shell pidof "$app" > /dev/null; then falhar "o app fechou ($1)"; fi
  if adb logcat -d -b crash | grep -q "$app"; then falhar "o app teve um erro ($1)"; fi
  echo "ok: $1"
}

# Toca no botão com este texto, sem diferenciar maiúsculas.
tocar() {
  local lugar
  for _ in $(seq 15); do
    adb shell uiautomator dump /sdcard/tela.xml > /dev/null 2>&1 || true
    lugar=$(adb shell cat /sdcard/tela.xml | tr '>' '\n' | grep -i "text=\"$1\"" | grep 'enabled="true"' \
      | sed -E 's/.*bounds="\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]".*/\1 \2 \3 \4/' | head -1)
    if [ -n "$lugar" ]; then
      # shellcheck disable=SC2086
      set -- $lugar
      adb shell input tap $((($1 + $3) / 2)) $((($2 + $4) / 2))
      return
    fi
    sleep 2
  done
  adb shell cat /sdcard/tela.xml | head -c 3000
  falhar "o botão $1 não apareceu"
}
adb install -r "$apk"
adb shell pm grant "$app" android.permission.POST_NOTIFICATIONS
adb logcat -c
adb shell am start -W -n "$app/.MainActivity"
sleep 20
aberto "abriu e ficou aberto"

# Com o app em segundo plano, o Android roda a conferência na hora.
adb shell input keyevent KEYCODE_HOME
adb shell cmd jobscheduler run -f "$app" 1 || falhar "a conferência não foi agendada"
for _ in $(seq 20); do
  if adb shell dumpsys notification --noredact | grep -q "Nova versão do app:"; then
    echo "ok: a notificação apareceu"
    avisou=1
    break
  fi
  sleep 3
done
[ -n "${avisou:-}" ] || falhar "a notificação não apareceu"

# O botão da notificação tira ela da tela e cancela as próximas conferências.
adb shell cmd statusbar expand-notifications
sleep 3
tocar "desativar avisos"
sleep 3
adb shell cmd statusbar collapse
adb shell cmd notification list
adb shell dumpsys activity broadcasts history | grep -m3 DesligarAviso || true
if adb shell cmd notification list | grep -q "|$app|"; then falhar "a notificação continuou na tela"; fi
if adb shell cmd jobscheduler run -f "$app" 1; then falhar "a conferência continuou agendada"; fi
echo "ok: o botão desativou os avisos"

adb shell am start -W -a gestao.ABRIR_ATUALIZACAO -n "$app/.MainActivity"
sleep 8
aberto "abriu pela notificação"

# Exportar: salva os dois arquivos pela tela do Android e abre a lista de apps.
esperar_aviso() {
  for _ in $(seq 40); do
    if adb logcat -d -s flutter | grep "EXPORTAR $1"; then return; fi
    sleep 2
  done
  falhar "exportar não chegou em: $1"
}
na_frente() { adb shell dumpsys activity activities | grep -m1 -E "ResumedActivity" || true; }

adb install -r "$exportador"
adb logcat -c
adb shell am start -W -n "$app/.MainActivity"
# Login com o Google: os dois endereços de volta abrem o app que já estava aberto.
esperar_google() {
  for _ in $(seq 30); do
    if adb logcat -d -s flutter | grep "GOOGLE $1"; then return; fi
    sleep 1
  done
  na_frente
  adb logcat -d -s flutter ActivityTaskManager | tail -15
  falhar "o login com o Google não chegou em: $1"
}
esperar_google esperando
antes=$(adb shell pidof "$app")
for endereco in "gestaofinanceira://entrar?x=1" "https://gestaofinanceirainteligente.vercel.app/entrar?x=2"; do
  adb shell input keyevent KEYCODE_HOME
  adb shell am start -W -a android.intent.action.VIEW -c android.intent.category.BROWSABLE \
    -d "'$endereco'" -p "$app"
  esperar_google "voltou $endereco"
done
[ "$(adb logcat -d -s flutter | grep -c 'GOOGLE esperando')" = 1 ] || falhar "o login com o Google abriu o app duas vezes"
[ "$antes" = "$(adb shell pidof "$app")" ] || falhar "o app reiniciou na volta do Google"
aberto "a volta do login com o Google"

esperar_aviso destinos
pasta=$(mktemp -d)
for formato in excel sqlite; do
  esperar_aviso "salvando $formato"
  tocar save
  esperar_aviso "salvo $formato true"
done
adb pull "/sdcard/Download/Gestao Financeira - Teste - 2026-01-31.xlsx" "$pasta/a.xlsx"
adb pull "/sdcard/Download/Gestao Financeira - Teste - 2026-01-31.sqlite" "$pasta/a.sqlite"
python3 "$(dirname "$0")/conferir_exportados.py" "$pasta/a.xlsx" "$pasta/a.sqlite"

esperar_aviso outros
sleep 5
tela=$(na_frente)
echo "$tela"
case "$tela" in *Chooser*|*Resolver*) echo "ok: a lista de apps abriu" ;; *) falhar "a lista de apps não abriu" ;; esac
adb shell input keyevent KEYCODE_BACK
# O Android registra qual tela abriu para cada envio direto.
echo "apps de e-mail:"
adb shell cmd package query-activities --brief -a android.intent.action.SENDTO -d mailto: || true
for destino in $(adb logcat -d -s flutter | sed -n 's/.*EXPORTAR destinos //p' | tr -d '\r'); do
  case "$destino" in
    whatsapp) app_certo=com.whatsapp ;;
    drive) app_certo=com.google.android.apps.docs ;;
    email) app_certo= ;;
    *) continue ;;
  esac
  esperar_aviso "direto $destino"
  sleep 2
  aberta=$(adb logcat -d -s ActivityTaskManager | grep "START u0 {act=android.intent.action.SEND " | tail -1)
  echo "$aberta"
  case "$aberta" in *"cmp=$app_certo"*) echo "ok: abriu direto em $destino" ;; *) falhar "não abriu direto em $destino" ;; esac
done
esperar_aviso fim

# A janela do Google: sem conta no celular virtual, só confere se nada falta.
for _ in $(seq 30); do
  if adb logcat -d -s flutter | grep "JANELA "; then break; fi
  sleep 1
done
adb logcat -d -s flutter | grep -qE "JANELA (fechada|ErroApp|Timeout)" || falhar "a janela do Google não respondeu"
aberto "a janela do Google respondeu"

# Lançado sem internet: com o app fechado, o envio roda quando ela volta.
esperar_envio() {
  for _ in $(seq "${2:-30}"); do
    if adb logcat -d -s flutter | grep "ENVIO $1"; then return 0; fi
    sleep 2
  done
  return 1
}
esperar_envio "guardado pão null" || falhar "a cópia não foi guardada no celular"
adb shell svc wifi disable
adb shell svc data disable
esperar_envio agendado || falhar "o envio não foi agendado"
sleep 5
if esperar_envio "sem tela" 1; then
  echo "aviso: a internet do celular virtual não desligou a tempo"
else
  adb shell input keyevent KEYCODE_HOME
  sleep 3
  adb shell am kill "$app"
  sleep 2
  if adb shell pidof "$app" > /dev/null; then echo "aviso: o app continuou na memória"; fi
  adb shell svc wifi enable
  adb shell svc data enable
  if ! esperar_envio "sem tela pão" 45; then
    echo "o Android ainda não rodou sozinho; pedindo"
    adb shell cmd jobscheduler run -f "$app" 2 || falhar "o envio não estava na agenda"
    esperar_envio "sem tela pão" || falhar "o envio com o app fechado não rodou"
  fi
  adb logcat -d -s EnvioPendente | grep -q "tudo enviado" || falhar "o envio não terminou"
  echo "ok: o envio com o app fechado"
fi
