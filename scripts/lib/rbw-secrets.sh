# Sourced by scripts and the shell, not run directly.

load_rbw_secret() {
    local name=$1 item=$2
    [[ -n ${!name:-} ]] || export "$name=$(rbw get "$item" 2>/dev/null)"
}

# Usage: run_with_secrets VAR='rbw item' ... -- command [args...]
run_with_secrets() {
    local -a specs=()
    while [[ $# -gt 0 && $1 != -- ]]; do
        specs+=("$1")
        shift
    done
    shift
    (
        for spec in "${specs[@]}"; do
            load_rbw_secret "${spec%%=*}" "${spec#*=}"
        done
        exec "$@"
    )
}
