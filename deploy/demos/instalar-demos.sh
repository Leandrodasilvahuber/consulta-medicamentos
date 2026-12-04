#!/bin/bash
# Instala (idempotente) os serviços da EC2 demos: aviso de pronto no boot e desligamento por ociosidade.
# Chamado pelo deploy/instalar.sh a cada deploy do Consultas; pode rodar sozinho (como root).
set -euo pipefail
D=$(cd "$(dirname "$0")" && pwd)
command -v aws >/dev/null || [ -x /snap/bin/aws ] || snap install aws-cli --classic >/dev/null
install -m 755 "$D/demos-pronto.sh" /usr/local/bin/demos-pronto.sh
install -m 755 "$D/demos-ocioso.sh" /usr/local/bin/demos-ocioso.sh
cat > /etc/systemd/system/demos-pronto.service <<'UNIT'
[Unit]
Description=Demos: avisa a DemosFunction quando as demos respondem
After=docker.service network-online.target
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/demos-pronto.sh

[Install]
WantedBy=multi-user.target
UNIT
cat > /etc/systemd/system/demos-ocioso.service <<'UNIT'
[Unit]
Description=Demos: desliga a EC2 sem acesso

[Service]
Type=oneshot
ExecStart=/usr/local/bin/demos-ocioso.sh
UNIT
cat > /etc/systemd/system/demos-ocioso.timer <<'UNIT'
[Unit]
Description=Demos: confere a ociosidade a cada minuto

[Timer]
OnBootSec=2min
OnUnitActiveSec=1min

[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload
systemctl enable demos-pronto.service >/dev/null
systemctl enable --now demos-ocioso.timer >/dev/null
echo "demos: serviços instalados (pronto no boot, ociosidade a cada minuto)"
