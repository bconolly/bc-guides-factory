seed_rng() { RANDOM=${PROP_SEED:-$1}; echo "property seed: ${PROP_SEED:-$1} (PROP_SEED=<n> replays it)"; }
pick() { local a=("$@"); PICK="${a[RANDOM % ${#a[@]}]}"; }
