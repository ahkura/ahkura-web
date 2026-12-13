# ahkura-web
Sitio web corporativo de AHKURA Studio — **https://www.ahkura.com**

## Cómo funciona
```
git push (main) → GitHub Actions → S3 privado → CloudFront (HTTPS) → www.ahkura.com
ahkura.com (GoDaddy, reenvío 301) ───────────────────────────────────↗
```
- Solo S3 + CloudFront, todo creado con **CloudFormation** (2 stacks: `ahkura-web-cert` y `ahkura-web`).
- DNS en **GoDaddy**: `www` apunta a CloudFront por CNAME; el dominio raíz se reenvía a `www` (GoDaddy no permite apuntar el raíz a CloudFront).
- Sin llaves de AWS guardadas: GitHub entra con OIDC y un rol que solo puede tocar este bucket y esta distribución.
- Versiones anteriores en S3 por 30 días + todo el historial en git.

## Costo estimado (sitio pequeño)
| Servicio | Costo |
|---|---|
| S3 (unos MB) | centavos de dólar al mes |
| CloudFront | gratis hasta 1 TB y 10 M de visitas/mes (capa gratuita permanente) |
| CloudFront Function (redirección) | gratis hasta 2 M de ejecuciones/mes |
| Certificado SSL (ACM), CloudFormation, rol IAM | gratis |
| GitHub Actions (repo público) | gratis |

**Total esperado: menos de 1 USD al mes.** No usa Route 53 ni servidores.

## Puesta en marcha (una sola vez)
1. Consola AWS con la cuenta personal **AWShugo (846787856345)**, región **N. Virginia (us-east-1)** → abre **CloudShell**.
2. Ejecuta:
   ```bash
   git clone https://github.com/ahkura/ahkura-web.git && cd ahkura-web
   bash infra/bootstrap.sh
   ```
3. **GoDaddy (1 de 2):** el script muestra 1–2 registros CNAME de validación. Créalos en GoDaddy → DNS y espera (5–30 min). Si CloudShell se cierra, vuelve a correr el script.
4. **GoDaddy (2 de 2):** al terminar, el script muestra el CNAME `www` → CloudFront y el reenvío `ahkura.com` → `https://www.ahkura.com`.
5. Copia las 3 variables que imprime a GitHub → *Settings → Secrets and variables → Actions → Variables*.
6. GitHub → *Actions → Publicar ahkura.com → Run workflow*.

## Día a día
Edita `site/`, haz commit y push a `main`. En ~1 minuto está publicado.
Número de WhatsApp: `site/assets/main.js`.
