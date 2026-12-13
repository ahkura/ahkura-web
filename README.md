# ahkura-web
Sitio web corporativo de AHKURA Studio — **https://ahkura.com**

## Cómo funciona
```
git push (main)  →  GitHub Actions  →  S3 privado  →  CloudFront (HTTPS)  →  ahkura.com
```
- Sin llaves de AWS guardadas: GitHub entra a AWS con OIDC y un rol que solo puede tocar este bucket y esta distribución.
- Bucket con versionado (60 días) para regresar a versiones anteriores; además, todo el historial vive en git.
- `www.ahkura.com` redirige a `ahkura.com`; HTTPS con certificado ACM gratuito.

## Estructura
| Carpeta | Qué es |
|---|---|
| `site/` | El sitio (lo que se publica). Número de WhatsApp en `site/assets/main.js`. |
| `infra/ahkura-web.yaml` | CloudFormation: S3 + CloudFront + ACM + Route 53 + rol OIDC. |
| `infra/bootstrap.sh` | Crea la infraestructura una sola vez desde AWS CloudShell. |
| `.github/workflows/deploy.yml` | Publica automáticamente en cada push a `main`. |

## Puesta en marcha (una sola vez)
1. Entra a la consola de AWS con tu cuenta personal **AWshugo (846787856345)** → abre **CloudShell** (región N. Virginia `us-east-1`).
2. Ejecuta:
   ```bash
   git clone https://github.com/ahkura/ahkura-web.git && cd ahkura-web
   bash infra/bootstrap.sh
   ```
   Tarda ~5–15 min (el certificado y CloudFront son lo más lento).
3. Copia las 3 variables que imprime a GitHub → *Settings → Secrets and variables → Actions → Variables*.
4. GitHub → *Actions → Publicar ahkura.com → Run workflow*. Listo.

Si `ahkura.com` **no** está en Route 53 de esa cuenta, el script te avisa: crea los CNAME de validación que muestra ACM en tu proveedor de DNS y apunta el dominio a CloudFront.

## Día a día
Edita `site/`, haz commit y push a `main`. En ~1 minuto está publicado.
