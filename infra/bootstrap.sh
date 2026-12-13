#!/usr/bin/env bash
# Crea (o actualiza) toda la infraestructura de ahkura.com en la cuenta AWS
# en la que estes conectado. Pensado para correr UNA vez en AWS CloudShell
# de tu cuenta personal (Hugo). Despues, todo se publica solo con git push.
#
#   git clone https://github.com/ahkura/ahkura-web.git && cd ahkura-web
#   bash infra/bootstrap.sh
set -euo pipefail

DOMAIN="${DOMAIN:-ahkura.com}"
REPO="${REPO:-ahkura/ahkura-web}"
STACK="${STACK:-ahkura-web}"
EXPECTED_ACCOUNT="${EXPECTED_ACCOUNT:-846787856345}"   # cuenta personal AWshugo
REGION="us-east-1"   # obligatorio para el certificado de CloudFront
export AWS_DEFAULT_REGION="$REGION"

ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
echo "Cuenta AWS: $ACCOUNT  |  dominio: $DOMAIN  |  repo: $REPO"
if [[ "$ACCOUNT" != "$EXPECTED_ACCOUNT" ]]; then
  echo "ALTO: estas en la cuenta $ACCOUNT, pero ahkura.com va en $EXPECTED_ACCOUNT (AWshugo)."
  echo "Cambia de cuenta en la consola y vuelve a abrir CloudShell."; exit 1
fi

# 1) Zona de Route 53 (si existe, el certificado y el DNS se hacen solos)
ZONE=$(aws route53 list-hosted-zones-by-name --dns-name "$DOMAIN" \
  --query "HostedZones[?Name=='${DOMAIN}.'] | [0].Id" --output text | sed 's#/hostedzone/##')
[[ "$ZONE" == "None" ]] && ZONE=""
if [[ -z "$ZONE" ]]; then
  echo "AVISO: no hay zona de Route 53 para $DOMAIN en esta cuenta."
  echo "El certificado quedara esperando validacion: CloudFormation mostrara los CNAME"
  echo "en la consola de ACM (us-east-1) y tendras que crearlos en tu proveedor de DNS."
else
  echo "Zona Route 53: $ZONE"
fi

# 2) Proveedor OIDC de GitHub (solo se crea si no existe)
if aws iam get-open-id-connect-provider \
     --open-id-connect-provider-arn "arn:aws:iam::${ACCOUNT}:oidc-provider/token.actions.githubusercontent.com" >/dev/null 2>&1; then
  OIDC=false; echo "Proveedor OIDC de GitHub: ya existe"
else
  OIDC=true;  echo "Proveedor OIDC de GitHub: se creara"
fi

# 3) Stack
aws cloudformation deploy \
  --stack-name "$STACK" \
  --template-file "$(dirname "$0")/ahkura-web.yaml" \
  --capabilities CAPABILITY_NAMED_IAM \
  --no-fail-on-empty-changeset \
  --parameter-overrides DomainName="$DOMAIN" HostedZoneId="$ZONE" \
      GitHubRepo="$REPO" CreateOIDCProvider="$OIDC"

out() { aws cloudformation describe-stacks --stack-name "$STACK" \
  --query "Stacks[0].Outputs[?OutputKey=='$1'].OutputValue" --output text; }

BUCKET=$(out BucketName); DIST=$(out DistributionId)
ROLE=$(out DeployRoleArn); CF=$(out CloudFrontDomain)

cat <<EOF

==================== LISTO ====================
Pon estas 3 VARIABLES en GitHub:
  github.com/${REPO}/settings/variables/actions

  AWS_DEPLOY_ROLE_ARN         = ${ROLE}
  S3_BUCKET                   = ${BUCKET}
  CLOUDFRONT_DISTRIBUTION_ID  = ${DIST}

(o con gh CLI:)
  gh variable set AWS_DEPLOY_ROLE_ARN -R ${REPO} -b "${ROLE}"
  gh variable set S3_BUCKET -R ${REPO} -b "${BUCKET}"
  gh variable set CLOUDFRONT_DISTRIBUTION_ID -R ${REPO} -b "${DIST}"

CloudFront: https://${CF}
EOF
[[ -z "$ZONE" ]] && echo "DNS externo: apunta ${DOMAIN} y www.${DOMAIN} (ALIAS/CNAME) a ${CF}"
echo "Luego: Actions > 'Publicar ahkura.com' > Run workflow (o cualquier git push a main)."
