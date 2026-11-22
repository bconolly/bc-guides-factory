#!/usr/bin/env bash
# Start Postgres (+ Ollama if it is not already running natively), pull the embedding
# model and install the Python env. Safe to run again.
#   scripts/setup.sh            # core deps
#   scripts/setup.sh --eval     # also install Giskard + anthropic for the LLM judge
. "$(dirname "$0")/_common.sh"

extra=""
[ "${1:-}" = "--eval" ] && extra="--extra eval"

need docker "Install Docker Desktop (or Docker Engine) and start it."
need uv     "Install uv: https://docs.astral.sh/uv/getting-started/installation/"
need curl   "Install curl."
docker info >/dev/null 2>&1 || die "Docker is installed but not running. Start Docker and try again."
docker compose version >/dev/null 2>&1 || die "'docker compose' (v2) is not available."

if [ -z "$(docker compose ps -q ollama 2>/dev/null)" ] && ollama_up; then
  say "Ollama already running natively at $OLLAMA_URL, starting Postgres only"
  docker compose up -d db || die "Could not start Postgres. See the docker error above."
  native_ollama=1
else
  say "Starting Postgres and Ollama containers"
  docker compose up -d || die "Could not start the containers. See the docker error above."
  native_ollama=0
fi

say "Waiting for Postgres to be healthy"
for _ in $(seq 1 60); do
  [ "$(db_health)" = healthy ] && break
  sleep 2
done
[ "$(db_health)" = healthy ] \
  || die "Postgres did not become healthy. See: docker compose logs db"

say "Waiting for Ollama"
for _ in $(seq 1 30); do ollama_up && break; sleep 2; done
ollama_up || die "Ollama is not answering at $OLLAMA_URL. See: docker compose logs ollama"

if curl -fsS "$OLLAMA_URL/api/tags" | grep -q "\"$RAG_EMBED_MODEL"; then
  say "Model $RAG_EMBED_MODEL already present"
else
  say "Pulling $RAG_EMBED_MODEL (about 270 MB, first time only)"
  if [ "$native_ollama" = 1 ]; then
    need ollama "Ollama is running natively but the 'ollama' CLI is not on PATH."
    ollama pull "$RAG_EMBED_MODEL"
  else
    docker compose exec -T ollama ollama pull "$RAG_EMBED_MODEL"
  fi
fi

say "Installing Python env (uv sync $extra)"
# shellcheck disable=SC2086
uv sync $extra

db_up || die "Python env installed but cannot connect to $RAG_DATABASE_URL."
say "Setup done. Next: scripts/ingest.sh"
