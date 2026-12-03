# kobold-paas

PaaS com Docker, Traefik e Cloudflare Tunnel. Sem portas publicadas.

## Instalação

Requer Git e Docker com Compose v2.

```bash
sudo install -d -o "$USER" -g "$(id -gn)" /srv/paas
git clone https://github.com/hugoalexsander/kobold-paas.git /srv/paas
cd /srv/paas
install -m 600 infra/traefik/.env.example infra/traefik/.env
nano infra/traefik/.env   # TUNNEL_TOKEN do túnel
scripts/traefik.sh up -d
```

## Cloudflare

- **Túnel:** nome público `*.kobold.xyz` para `http://traefik:80`.
- **DNS:** CNAME `*` para `<ID-DO-TUNEL>.cfargotunnel.com`, com proxy.
- **HTTPS:** ative "Always Use HTTPS".
- **Apps privadas:** crie a política no Cloudflare Access antes do deploy.

Domínios fora de `*.kobold.xyz` exigem nome público e DNS próprios.

## Deploy

```bash
scripts/deploy.sh <nome> <diretorio|repositorio> [dominio] [porta]
```

- A app precisa de um `Dockerfile` na raiz e deve escutar em `0.0.0.0`.
- Padrões: `<nome>.kobold.xyz` e porta `3000` (`paas.cfg`).
- Repita domínio e porta a cada deploy, se não forem os padrões.
- `apps/<nome>/src` é substituído a cada deploy de repositório.
- Variáveis: edite `apps/<nome>/.env` e refaça o deploy.
- Repositórios privados: use SSH.
