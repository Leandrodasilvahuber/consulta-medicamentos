#!/bin/bash
# Roda NA EC2, como root, chamado pelo SSM Run Command (deploy/enviar-ssm.sh). Sem SSH.
# $1 = pasta com o pacote do repositório já extraído.
# Os segredos do Strapi ficam em /etc/medicamentos.env (gerados no 1º deploy, nunca no repositório).
set -euo pipefail
SRC=${1:?pasta do pacote}
APP=/opt/medicamentos
SEGREDOS=/etc/medicamentos.env

rsync -a --delete --exclude node_modules --exclude .git "$SRC"/ "$APP"/

if [ ! -f "$SEGREDOS" ]; then
  r() { openssl rand -base64 24 | tr -d '/+='; }
  umask 077
  cat > "$SEGREDOS" <<SEG
STRAPI_APP_KEYS=$(r),$(r),$(r),$(r)
STRAPI_API_TOKEN_SALT=$(r)
STRAPI_ADMIN_JWT_SECRET=$(r)
STRAPI_TRANSFER_TOKEN_SALT=$(r)
STRAPI_JWT_SECRET=$(r)
SEG
fi
set -a
# shellcheck disable=SC1090
. "$SEGREDOS"
set +a

cd "$APP"
# a saída do build/pull estoura o limite do SSM: vai inteira para o log, e aqui só o final
LOG=/var/log/medicamentos-deploy.log
if ! COMPOSE_PROGRESS=plain SKIP_E2E=1 bash scripts/deploy.sh aws > "$LOG" 2>&1; then
  grep -v -E 'Download|Extract|Pull|Waiting|Verifying' "$LOG" | tail -60
  exit 1
fi
grep -v -E 'Download|Extract|Pull|Waiting|Verifying|^#' "$LOG" | tail -25
curl -fsS -m 5 http://localhost/medicamentos/api/venda/products >/dev/null && echo "API pelo prefixo /medicamentos: ok"
docker image prune -f >/dev/null
# EC2 demos (sob demanda): aviso de pronto no boot e desligamento por ociosidade
bash "$SRC/deploy/demos/instalar-demos.sh"
free -m | sed -n 1,3p
