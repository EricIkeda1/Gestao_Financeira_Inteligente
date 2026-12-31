#!/usr/bin/env bash
# Instala o APK no celular (virtual ou ligado por USB), abre e confere se o app
# continua aberto e se a notificação de versão nova aparece.
# O APK precisa ter um número de versão menor que o publicado.
set -euo pipefail
apk=$1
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

adb shell am start -W -a gestao.ABRIR_ATUALIZACAO -n "$app/.MainActivity"
sleep 8
aberto "abriu pela notificação"
