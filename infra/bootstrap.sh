#!/usr/bin/env bash
# Crea (o actualiza) la infraestructura de ahkura.com en la cuenta AWShugo.
# DNS en GoDaddy. Correr en AWS CloudShell (us-east-1):
#
#   git clone https://github.com/ahkura/ahkura-web.git && cd ahkura-web
#   bash infra/bootstrap.sh
#
# Se puede volver a correr cuantas veces quieras: reutiliza lo que ya existe.
set -euo pipefail

DOMAIN="${DOMAIN:-ahkura.com}"
WWW="www.${DOMAIN}"
REPO="${REPO:-ahkura/ahkura-web}"
STACK="${STACK:-ahkura-web}"
EXPECTED_ACCOUNT="${EXPECTED_ACCOUNT:-846787856345}"   # cuenta personal AWShugo
# Asistente IA: solo se crea si lo pides:  ASISTENTE=si bash infra/bootstrap.sh
#   (para quitarlo despues:                ASISTENTE=no bash infra/bootstrap.sh)
ASISTENTE="${ASISTENTE:-}"
export AWS_DEFAULT_REGION="us-east-1"                  # obligatorio para CloudFront

ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
echo "Cuenta AWS: $ACCOUNT  |  sitio: https://${WWW}  |  repo: $REPO"
if [[ "$ACCOUNT" != "$EXPECTED_ACCOUNT" ]]; then
  echo "ALTO: estas en la cuenta $ACCOUNT, pero ahkura.com va en $EXPECTED_ACCOUNT (AWShugo)."
  echo "Cambia de cuenta en la consola y vuelve a abrir CloudShell."; exit 1
fi

# ---------- 1) Certificado SSL gratuito (CloudFormation + ACM) ----------
CSTACK="${STACK}-cert"
cstatus() { aws cloudformation describe-stacks --stack-name "$CSTACK" \
  --query "Stacks[0].StackStatus" --output text 2>/dev/null || echo NONE; }
if [[ "$(cstatus)" == "NONE" ]]; then
  aws cloudformation create-stack --stack-name "$CSTACK" \
    --template-body "file://$(dirname "$0")/ahkura-cert.yaml" \
    --parameters ParameterKey=DomainName,ParameterValue="$DOMAIN" >/dev/null
  echo "Stack del certificado creado: $CSTACK"
fi
CERT=""
for i in $(seq 1 30); do
  CERT=$(aws cloudformation describe-stack-resource --stack-name "$CSTACK" \
    --logical-resource-id Certificate --query StackResourceDetail.PhysicalResourceId \
    --output text 2>/dev/null || true)
  [[ "$CERT" == arn:* ]] && break; sleep 5
done
[[ "$CERT" == arn:* ]] || { echo "No se obtuvo el certificado; revisa el stack $CSTACK"; exit 1; }
echo "Certificado: $CERT"

if [[ "$(cstatus)" != "CREATE_COMPLETE" ]]; then
  sleep 10
  echo
  echo "=========== PASO EN GODADDY (1 de 2) ==========="
  echo "GoDaddy > Mis productos > ahkura.com > DNS > Agregar registro nuevo"
  echo "Crea estos registro(s) tipo CNAME (si salen dos iguales, crea solo uno):"
  echo "  OJO: en 'Nombre' NO pongas '.ahkura.com.' al final; GoDaddy lo agrega solo."
  echo
  aws acm describe-certificate --certificate-arn "$CERT" \
    --query "Certificate.DomainValidationOptions[].ResourceRecord.[Name,Value]" --output text |
    sort -u | while read -r n v; do
      echo "  Tipo:   CNAME"
      echo "  Nombre: ${n%.${DOMAIN}.}"
      echo "  Valor:  ${v%.}"
      echo "  TTL:    1 hora"
      echo
    done
  echo "Esperando a que AWS valide el certificado (normalmente 5-30 min)..."
  echo "(Si CloudShell se cierra, vuelve a correr el script: continua donde se quedo.)"
  aws cloudformation wait stack-create-complete --stack-name "$CSTACK" || {
    echo "Aun no valida. Revisa los CNAME en GoDaddy y vuelve a correr el script."; exit 1; }
fi
echo "Certificado VALIDADO."

# ---------- 2) Proveedor OIDC de GitHub ----------
if aws cloudformation describe-stack-resource --stack-name "$STACK" --logical-resource-id GitHubOIDC >/dev/null 2>&1; then
  OIDC=true;  echo "Proveedor OIDC de GitHub: administrado por este stack"
elif aws iam get-open-id-connect-provider \
     --open-id-connect-provider-arn "arn:aws:iam::${ACCOUNT}:oidc-provider/token.actions.githubusercontent.com" >/dev/null 2>&1; then
  OIDC=false; echo "Proveedor OIDC de GitHub: ya existe"
else
  OIDC=true;  echo "Proveedor OIDC de GitHub: se creara"
fi

# ---------- 3) S3 + CloudFront + rol de despliegue ----------
ST=$(aws cloudformation describe-stacks --stack-name "$STACK" --query "Stacks[0].StackStatus" --output text 2>/dev/null || echo NONE)
if [[ "$ST" == "ROLLBACK_COMPLETE" || "$ST" == "ROLLBACK_FAILED" ]]; then
  echo "Borrando intento fallido anterior ($ST)..."
  aws cloudformation delete-stack --stack-name "$STACK"
  aws cloudformation wait stack-delete-complete --stack-name "$STACK"
fi
# Aviso si www/ahkura.com ya estan en otra distribucion de ESTA cuenta
OTRA=$(aws cloudfront list-distributions --query "DistributionList.Items[?Aliases.Items && (contains(Aliases.Items, '${WWW}') || contains(Aliases.Items, '${DOMAIN}')) && Comment!='Sitio ${DOMAIN}'].[Id,DomainName]" --output text 2>/dev/null || true)
if [[ -n "$OTRA" ]]; then
  echo "ALTO: ${WWW} o ${DOMAIN} ya esta asignado a otra distribucion de CloudFront en esta cuenta:"
  echo "  $OTRA"
  echo "Quitale los 'Nombres de dominio alternativos' (CNAMEs) a esa distribucion y vuelve a correr el script."
  exit 1
fi
# Si no se indica, conserva lo que ya exista (no crea ni borra el asistente por accidente)
if [[ -z "$ASISTENTE" ]]; then
  if aws cloudformation describe-stack-resource --stack-name "$STACK" --logical-resource-id AsistenteFuncion >/dev/null 2>&1; then
    ASISTENTE=si; else ASISTENTE=no; fi
fi
if [[ "$ASISTENTE" == "si" ]]; then
  CON_IA=true
  echo
  echo "*** Asistente IA: ACTIVADO (Lambda + Bedrock Nova Lite + DynamoDB) ***"
  echo "    Costo variable: ~0.02 centavos de dolar por mensaje; tope de 200 mensajes/dia."
  echo "    Lambda, DynamoDB y logs entran en la capa gratuita."
  read -r -p "    Confirmas crear/mantener el asistente IA? (s/n) " ok; [[ "$ok" == "s" ]] || exit 1
else
  CON_IA=false; echo "Asistente IA: no se crea (sin costo)."
fi
echo "Creando S3 + CloudFront (5-10 min)..."
aws cloudformation deploy \
  --stack-name "$STACK" \
  --template-file "$(dirname "$0")/ahkura-web.yaml" \
  --capabilities CAPABILITY_NAMED_IAM \
  --no-fail-on-empty-changeset \
  --parameter-overrides DomainName="$DOMAIN" CanonicalHost="$WWW" \
      CertificateArn="$CERT" GitHubRepo="$REPO" CreateOIDCProvider="$OIDC" CrearAsistente="$CON_IA" || {
  echo; echo "FALLO. Causa:"
  aws cloudformation describe-stack-events --stack-name "$STACK" \
    --query "StackEvents[?contains(ResourceStatus,'FAILED')].[LogicalResourceId,ResourceStatusReason]" --output text | head -5
  exit 1; }

out() { aws cloudformation describe-stacks --stack-name "$STACK" \
  --query "Stacks[0].Outputs[?OutputKey=='$1'].OutputValue" --output text; }
BUCKET=$(out BucketName); DIST=$(out DistributionId)
ROLE=$(out DeployRoleArn); CF=$(out CloudFrontDomain)

cat <<EOF

=========== PASO EN GODADDY (2 de 2) ===========
DNS de ahkura.com:
  Tipo: CNAME   Nombre: www   Valor: ${CF}   TTL: 1 hora
  (si ya existe un CNAME 'www', EDITALO con este valor)

Reenvio del dominio raiz (GoDaddy > ahkura.com > DNS > Reenvio / Forwarding):
  Reenviar ahkura.com  ->  https://${WWW}
  Tipo: Permanente (301)   |   Reenviar solo (sin enmascaramiento)

=========== VARIABLES PARA GITHUB ===========
github.com/${REPO}/settings/variables/actions  ->  New repository variable

  AWS_DEPLOY_ROLE_ARN         = ${ROLE}
  S3_BUCKET                   = ${BUCKET}
  CLOUDFRONT_DISTRIBUTION_ID  = ${DIST}

Luego: GitHub > Actions > 'Publicar ahkura.com' > Run workflow.
EOF
