# Shared helpers for the scripts in this folder. Sourced, not run.
set -euo pipefail

CALLER_PWD="$PWD"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# Optional local overrides (not committed): RAG_DATABASE_URL, OLLAMA_URL, RAG_EMBED_MODEL, ...
if [ -f "$ROOT/.env" ]; then set -a; . "$ROOT/.env"; set +a; fi

export RAG_DB_PORT="${RAG_DB_PORT:-5433}"
export RAG_DATABASE_URL="${RAG_DATABASE_URL:-postgresql://rag:rag@localhost:$RAG_DB_PORT/rag}"
export OLLAMA_URL="${OLLAMA_URL:-http://localhost:11434}"
export RAG_EMBED_MODEL="${RAG_EMBED_MODEL:-nomic-embed-text}"

say()  { printf '\033[1m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[33mWARN: %s\033[0m\n' "$*" >&2; }
die()  { printf '\033[31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

need() { # need <command> <install hint>
  command -v "$1" >/dev/null 2>&1 || die "'$1' not found. $2"
}

ollama_up() { curl -fsS --max-time 3 "$OLLAMA_URL/api/tags" >/dev/null 2>&1; }

db_up() {
  uv run --quiet python - <<'PY' >/dev/null 2>&1
import os, psycopg
psycopg.connect(os.environ["RAG_DATABASE_URL"], connect_timeout=3).close()
PY
}

require_db() {
  db_up || die "Cannot reach Postgres at $RAG_DATABASE_URL. Run scripts/setup.sh first."
}

require_embedder() {
  # RAG_EMBEDDER=hash is the offline smoke-test embedder; it needs no Ollama.
  [ "${RAG_EMBEDDER:-ollama}" = "hash" ] && { warn "RAG_EMBEDDER=hash: results are NOT semantic, do not judge quality from them."; return; }
  ollama_up || die "Cannot reach Ollama at $OLLAMA_URL. Run scripts/setup.sh first (or start Ollama)."
  curl -fsS "$OLLAMA_URL/api/tags" | grep -q "\"$RAG_EMBED_MODEL" \
    || die "Ollama has no '$RAG_EMBED_MODEL' model. Run scripts/setup.sh (it pulls the model)."
}

db_health() { # empty when the container is not running
  local cid; cid="$(docker compose ps -q db 2>/dev/null || true)"
  [ -n "$cid" ] && docker inspect -f '{{.State.Health.Status}}' "$cid" 2>/dev/null || true
}
