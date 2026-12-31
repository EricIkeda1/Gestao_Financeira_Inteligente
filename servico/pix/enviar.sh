#!/usr/bin/env bash
# Publica o serviço no Neon. Roda no GitHub Actions, com os secrets do repositório:
# a senha do banco é sorteada aqui, e ninguém a vê.
set -euo pipefail
cd "$(dirname "$0")"
banco=spring-dust-01642656
pagamentos=spring-mouse-63452495
login=https://ep-rapid-wave-b60ly5mc.neonauth.c-2.sa-east-1.aws.neon.tech/neondb/auth

if [ -n "${TOKEN_REAL:-}" ]; then
  modo=real token=$TOKEN_REAL
else
  modo=teste token=$TOKEN_TESTE
fi
echo "Modo: $modo"

dono=$(npx neonctl connection-string production --project-id "$banco" --database-name neondb)
senha=$(openssl rand -hex 32)
echo "::add-mask::$dono"
echo "::add-mask::$senha"
restrito=$(DONO=$dono SENHA=$senha node -e '
  const u = new URL(process.env.DONO); u.username = "pagamentos"; u.password = process.env.SENHA; console.log(u.href)')
echo "::add-mask::$restrito"

psql "$dono" -v ON_ERROR_STOP=1 -q <<< "alter role pagamentos login password '$senha'"
npx neonctl functions deploy pix --project-id "$pagamentos" --src index.ts \
  --env "BANCO=$restrito" --env "MERCADOPAGO_TOKEN=$token" --env "MODO=$modo" --env "LOGIN_URL=$login"

endereco=$(npx neonctl functions list --project-id "$pagamentos" --output json | jq -r '.[] | select(.slug == "pix").invocation_url')
echo "Endereço: $endereco"
# Sem login, tem que recusar; qualquer outra resposta é defeito.
for _ in 1 2 3 4 5; do
  resposta=$(curl -sS -o /dev/null -w '%{http_code}' -X POST "${endereco%/}/criar" || true)
  if [ "$resposta" = 401 ]; then echo "ok: no ar e recusando quem não entrou"; exit 0; fi
  sleep 3
done
echo "O serviço respondeu $resposta" && exit 1
