#!/usr/bin/env bash
# Publica o serviço no Neon, como o do Pix: a senha do banco é sorteada aqui, no
# GitHub Actions, e ninguém a vê.
set -euo pipefail
cd "$(dirname "$0")"
banco=spring-dust-01642656
# O Neon Functions não existe em São Paulo: fica no mesmo projeto do Pix.
servicos=spring-mouse-63452495
google=605864048016-gts3m5qi8ohqk5isod6au8jsteu2qaum.apps.googleusercontent.com

dono=$(npx neonctl connection-string production --project-id "$banco" --database-name neondb)
senha=$(openssl rand -hex 32)
echo "::add-mask::$dono"
echo "::add-mask::$senha"
restrito=$(DONO=$dono SENHA=$senha node -e '
  const u = new URL(process.env.DONO); u.username = "entradas"; u.password = process.env.SENHA; console.log(u.href)')
echo "::add-mask::$restrito"

psql "$dono" -v ON_ERROR_STOP=1 -q <<< "alter role entradas login password '$senha'"
npx neonctl functions deploy entrar --project-id "$servicos" --src index.ts \
  --env "BANCO=$restrito" --env "GOOGLE_CLIENT_ID=$google"

endereco=$(npx neonctl functions list --project-id "$servicos" --output json | jq -r '.[] | select(.slug == "entrar").invocation_url')
echo "Endereço: $endereco"
# O papel do serviço entra no banco, mas não lê as contas.
if psql "$restrito" -qAt -c 'select count(*) from neon_auth."user"' 2> /dev/null; then
  echo "O serviço consegue ler as contas" && exit 1
fi
psql "$restrito" -v ON_ERROR_STOP=1 -qAt -c "select 'ok: o serviço entra no banco'"
# Um comprovante falso tem que ser recusado; qualquer outra resposta é defeito.
for _ in 1 2 3 4 5; do
  resposta=$(curl -sS -w ' %{http_code}' -X POST -H 'Content-Type: application/json' \
    -d '{"comprovante":"falso"}' "${endereco%/}/google" || true)
  if [ "$resposta" = '{"code":"COMPROVANTE"} 401' ]; then echo "ok: no ar e recusando comprovante falso"; exit 0; fi
  sleep 3
done
echo "O serviço respondeu $resposta" && exit 1
