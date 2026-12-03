# kobold-paas

PaaS pessoal com Docker, Traefik e Cloudflare Tunnel, no domínio `kobold.xyz`.

O repositório se chama `kobold-paas`; no servidor, fica em `/srv/paas`.

```
Internet -> Cloudflare (HTTPS) -> túnel -> cloudflared -> traefik:80 -> app
```

O servidor não publica portas. O HTTPS termina na Cloudflare.

## 1. Instalação no servidor

Requisitos: Git, Docker com Compose v2 e um usuário com acesso ao Docker.

```bash
sudo install -d -o "$USER" -g "$(id -gn)" /srv/paas
git clone https://github.com/hugoalexsander/kobold-paas.git /srv/paas
cd /srv/paas
```

## 2. Token do túnel

No painel Zero Trust da Cloudflare, crie um túnel do tipo Cloudflared e copie o
token. Depois, no servidor:

```bash
install -m 600 infra/traefik/.env.example infra/traefik/.env
nano infra/traefik/.env   # preencha TUNNEL_TOKEN=
```

Nunca versione esse arquivo. `scripts/traefik.sh config` mostra o token na tela.

## 3. Cloudflare

1. **Nome público do túnel:** `*.kobold.xyz`, serviço `http://traefik:80`.
2. **DNS:** CNAME `*` para `<ID-DO-TUNEL>.cfargotunnel.com`, com proxy ativado.
   O nome público curinga pode não criar esse registro automaticamente.
3. **HTTPS:** em SSL/TLS > Edge Certificates, ative **Always Use HTTPS**.
4. **Apps privadas:** em Zero Trust > Access > Applications, crie uma aplicação
   Self-hosted para o domínio da app, com uma política que permita só os
   usuários desejados. Faça isso **antes** do deploy: sem a política, a app
   fica pública assim que sobe.

O certificado gratuito cobre um nível (`app.kobold.xyz`), mas não
`a.b.kobold.xyz`. Domínios fora de `*.kobold.xyz` precisam de um nome público
próprio no túnel e de um registro DNS.

## 4. Iniciar a infraestrutura

```bash
scripts/traefik.sh up -d
scripts/traefik.sh ps
scripts/traefik.sh logs -f
```

## 5. Publicar uma aplicação

A aplicação precisa ter um `Dockerfile` na raiz e escutar em `0.0.0.0` na porta
informada.

```bash
scripts/deploy.sh <nome> <diretorio|repositorio> [dominio] [porta]

scripts/deploy.sh blog /srv/codigo/blog
scripts/deploy.sh api git@github.com:usuario/api.git api.kobold.xyz 8080
```

- O diretório é um caminho no servidor.
- O repositório é clonado em `apps/<nome>/src` e renovado a cada deploy;
  alterações feitas ali são perdidas. Para repositórios privados, use SSH.
- Padrões, definidos em `paas.cfg`: domínio `<nome>.kobold.xyz` e porta `3000`.
- Domínio e porta não são lembrados: repita-os em cada deploy.
- Variáveis da app ficam em `apps/<nome>/.env`, criado no primeiro deploy e
  nunca apagado. Depois de editar, refaça o deploy. Coloque entre aspas simples
  os valores que contêm `$`.

Para parar uma aplicação:

```bash
docker compose -p app-<nome> -f apps/<nome>/compose.yaml down
```

## Segurança

O Traefik lê o socket do Docker para descobrir as apps. Mesmo com `:ro`, quem
invadir o Traefik pode controlar o servidor; mantenha a imagem atualizada com
`scripts/traefik.sh pull` e `scripts/traefik.sh up -d`.
