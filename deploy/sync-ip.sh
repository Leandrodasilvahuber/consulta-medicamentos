#!/bin/bash
# A EC2 medicamentos não tem Elastic IP: depois de um stop/start o DNS público muda (reboot não muda).
# Grava o DNS atual em /medicamentos/origem-dominio e reaplica o stack do site, que lê o parâmetro
# na origem do /medicamentos*. Rode sempre que a instância voltar de um stop/start.
set -euo pipefail
REGION=us-east-1
SITE_STACK=leandrohuber-site
INSTANCE=$(aws cloudformation describe-stacks --region "$REGION" --stack-name medicamentos \
  --query "Stacks[0].Outputs[?OutputKey=='InstanceId'].OutputValue" --output text)

dns=$(aws ec2 describe-instances --region "$REGION" --instance-ids "$INSTANCE" \
  --query 'Reservations[0].Instances[0].PublicDnsName' --output text)
[ -n "$dns" ] && [ "$dns" != None ] || { echo "a EC2 está sem IP público (desligada?)" >&2; exit 1; }
echo "DNS atual: $dns"

atual=$(aws ssm get-parameter --region "$REGION" --name /medicamentos/origem-dominio --query Parameter.Value --output text 2>/dev/null || true)
aws ssm put-parameter --region "$REGION" --name /medicamentos/origem-dominio --type String --value "$dns" --overwrite >/dev/null
[ "${1:-}" = "--so-parametro" ] && exit 0
if [ "$atual" = "$dns" ]; then
  echo "o CloudFront já aponta para $dns"; exit 0
fi

params=$(aws cloudformation describe-stacks --region "$REGION" --stack-name "$SITE_STACK" \
  --query 'Stacks[0].Parameters[].ParameterKey' --output text | tr '\t' '\n' | sed 's/.*/ParameterKey=&,UsePreviousValue=true/')
aws cloudformation update-stack --region "$REGION" --stack-name "$SITE_STACK" --use-previous-template \
  --capabilities CAPABILITY_IAM CAPABILITY_AUTO_EXPAND --parameters $params >/dev/null
aws cloudformation wait stack-update-complete --region "$REGION" --stack-name "$SITE_STACK"
echo "/medicamentos* -> $dns"
