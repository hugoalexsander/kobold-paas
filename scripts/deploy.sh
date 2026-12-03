#!/usr/bin/env bash
# Uso: scripts/deploy.sh <nome> <diretorio|repositorio> [dominio] [porta]
set -euo pipefail

erro() { printf 'Erro: %s\n' "$*" >&2; exit 1; }

# Aspas simples do YAML; o $ é duplicado para o Compose não interpolar.
yaml() {
  local v=$1
  v=${v//\'/\'\'}
  v=${v//\$/\$\$}
  printf "'%s'" "$v"
}

if (( $# < 2 || $# > 4 )); then
  erro "uso: $0 <nome> <diretorio|repositorio> [dominio] [porta]"
fi

RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[[ -f "$RAIZ/paas.cfg" ]] || erro "paas.cfg não encontrado"
# shellcheck source=../paas.cfg
source "$RAIZ/paas.cfg"
: "${PAAS_DOMINIO:?defina em paas.cfg}" "${PAAS_PORTA_PADRAO:?defina em paas.cfg}"

NOME=$1
ORIGEM=$2
DOMINIO=${3:-$NOME.$PAAS_DOMINIO}
PORTA=${4:-$PAAS_PORTA_PADRAO}

# --- Validação ---------------------------------------------------------------
LC_ALL=C
ROTULO='[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?'

[[ ${#NOME} -le 59 && $NOME =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]] ||
  erro "nome inválido: use minúsculas, números e hífens (máximo 59, sem hífen nas pontas)"
[[ ${#DOMINIO} -le 253 && $DOMINIO =~ ^($ROTULO\.)+$ROTULO$ ]] ||
  erro "domínio inválido: $DOMINIO"
[[ $PORTA =~ ^[1-9][0-9]{0,4}$ ]] && (( PORTA <= 65535 )) ||
  erro "porta inválida: $PORTA (use 1 a 65535)"

command -v docker >/dev/null || erro "docker não encontrado"
docker network inspect proxy >/dev/null 2>&1 ||
  erro "rede 'proxy' não existe; execute antes: scripts/traefik.sh up -d"

APP="$RAIZ/apps/$NOME"
TMP=""
trap '[[ -z $TMP ]] || rm -rf -- "$TMP"' EXIT

# --- Código ------------------------------------------------------------------
if [[ -d $ORIGEM ]]; then
  CONTEXTO="$(cd -- "$ORIGEM" && pwd)"
  [[ $CONTEXTO != *$'\n'* ]] || erro "caminho do diretório inválido"
  [[ -f $CONTEXTO/Dockerfile ]] || erro "Dockerfile não encontrado em $CONTEXTO"
  mkdir -p "$APP"
elif [[ $ORIGEM =~ ^(https|ssh)://[^[:space:]]+$ || $ORIGEM =~ ^[a-zA-Z0-9_.]+@[a-zA-Z0-9.-]+:[^[:space:]]+$ ]]; then
  # A URL não é repetida na mensagem, pois pode conter um segredo.
  [[ ! $ORIGEM =~ ^https://[^/]*@ && ! $ORIGEM =~ ^ssh://[^/@]*:[^/]*@ ]] ||
    erro "não use credenciais na URL do repositório; use SSH"
  command -v git >/dev/null || erro "git não encontrado"
  mkdir -p "$APP"
  CONTEXTO="$APP/src"
  TMP="$(mktemp -d "$APP/.clone.XXXXXX")"
  git clone --depth 1 -- "$ORIGEM" "$TMP/novo"
  [[ -f $TMP/novo/Dockerfile ]] || erro "Dockerfile não encontrado na raiz do repositório"
  # Só troca o código anterior depois que o novo foi obtido e conferido.
  if [[ -e $CONTEXTO ]]; then mv -- "$CONTEXTO" "$TMP/antigo"; fi
  mv -- "$TMP/novo" "$CONTEXTO"
else
  erro "origem inválida: informe um diretório existente ou um repositório https/ssh"
fi

# --- Arquivos da aplicação ---------------------------------------------------
if [[ ! -e $APP/.env ]]; then
  (umask 077; : > "$APP/.env")
fi
chmod 600 "$APP/.env"

SERVICO="app-$NOME"
cat > "$APP/compose.yaml" <<YAML
# Gerado por scripts/deploy.sh; será sobrescrito no próximo deploy.
services:
  $SERVICO:
    build:
      context: $(yaml "$CONTEXTO")
    restart: unless-stopped
    env_file:
      - .env
    networks:
      - proxy
    labels:
      traefik.enable: "true"
      traefik.docker.network: "proxy"
      traefik.http.routers.$SERVICO.entrypoints: "web"
      traefik.http.routers.$SERVICO.rule: "Host(\`$DOMINIO\`)"
      traefik.http.services.$SERVICO.loadbalancer.server.port: "$PORTA"

networks:
  proxy:
    external: true
YAML

docker compose -p "$SERVICO" --project-directory "$APP" -f "$APP/compose.yaml" up -d --build

printf 'Deploy concluído: %s -> https://%s (porta interna %s)\n' "$NOME" "$DOMINIO" "$PORTA"
