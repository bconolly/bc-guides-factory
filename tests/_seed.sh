seed_rng() { RANDOM=${PROP_SEED:-$1}; echo "property seed: ${PROP_SEED:-$1} (PROP_SEED=<n> replays it)"; }
pick() { local a=("$@"); PICK="${a[RANDOM % ${#a[@]}]}"; }
ALPHABET=(0 1 2 9 . - y e s n o Y / d a ' ' $'\t' $'\e' '*' '$')
gen_text() { local n=$((RANDOM % 6)) i; TEXT=""; for ((i = 0; i < n; i++)); do pick "${ALPHABET[@]}"; TEXT="$TEXT$PICK"; done; }
