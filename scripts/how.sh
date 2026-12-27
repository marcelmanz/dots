#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$(readlink -f "$0")")/lib/rbw-secrets.sh"

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/how"
CACHE_DIR="$STATE_DIR/cache"

terminal_session_id() {
	local stat fields leader
	stat="$(<"/proc/$$/stat")"
	read -ra fields <<<"${stat##*) }"
	leader="${fields[3]}"
	stat="$(cat "/proc/$leader/stat" 2>/dev/null || true)"
	read -ra fields <<<"${stat##*) }"
	printf '%s-%s' "$leader" "${fields[19]:-0}"
}

CONVERSATION_DIR="${XDG_RUNTIME_DIR:-$STATE_DIR}/how/$(terminal_session_id)"
CACHED_EXCHANGE_FILE="$CONVERSATION_DIR/cached-exchange.md"
mkdir -p "$CACHE_DIR" "$CONVERSATION_DIR"

new_conversation=false
no_cache=false
pager=""
query_parts=()

while [[ $# -gt 0 ]]; do
	case "${1:-}" in
	--new | -n)
		new_conversation=true
		shift
		;;
	--no-cache)
		no_cache=true
		shift
		;;
	--pager)
		pager="$2"
		shift 2
		;;
	*)
		query_parts+=("$1")
		shift
		;;
	esac
done

if $new_conversation; then
	rm -f "$CONVERSATION_DIR"/*.jsonl "$CACHED_EXCHANGE_FILE"
	[[ ${#query_parts[@]} -eq 0 && -t 0 ]] && exit 0
fi

q="${query_parts[*]}"
if [[ -z "$q" ]]; then
	# if no query is provided show cached queries
	if [[ -t 0 ]] && [[ -t 1 ]]; then
		script_path="$(dirname "$0")/how-get-cache.sh"
		if [[ -x "$script_path" ]]; then
			exec "$script_path"
		elif command -v how-get-cache.sh >/dev/null 2>&1; then
			exec how-get-cache.sh
		else
			echo "how-get-cache.sh not found. Please install it." >&2
			exit 1
		fi
	else
		q="$(cat)"
	fi
fi

shopt -s nullglob
pi_sessions=("$CONVERSATION_DIR"/*.jsonl)
shopt -u nullglob

is_follow_up=false
cache_key="$q"
if [[ ${#pi_sessions[@]} -gt 0 || -f "$CACHED_EXCHANGE_FILE" ]]; then
	is_follow_up=true
	cache_key="$CONVERSATION_DIR"$'\n'"$q"
fi

query_hash="$(printf '%s' "$cache_key" | sha256sum | cut -d' ' -f1)"
cache_file="$CACHE_DIR/$query_hash"

if [[ -f "$cache_file" ]] && ! $is_follow_up && ! $no_cache; then
	printf 'Earlier I asked:\n\n%s\n\nYou answered:\n\n%s\n\n' "$q" "$(<"$cache_file")" >"$CACHED_EXCHANGE_FILE"
	if [[ -n "$pager" ]]; then
		$pager <"$cache_file"
	elif command -v bat >/dev/null && [[ -t 1 ]]; then
		bat --language markdown --paging never --style plain <"$cache_file"
	else
		cat "$cache_file"
	fi
	exit 0
fi

out="$(mktemp)"
err="$(mktemp)"

# Use Synthetic's fast small text model
# For quick how queries, speed matters more than max capability
model="syn:small:text"
load_rbw_secret SYNTHETIC_API_KEY 'synthetic.new api-key'

cmd=(pi -ne --provider synthetic --model "$model" --session-dir "$CONVERSATION_DIR" -p)
prompt=$'Answer concisely in Markdown.\n\n'"$q"

if [[ ${#pi_sessions[@]} -gt 0 ]]; then
	cmd+=(--fork "${pi_sessions[-1]}")
elif $is_follow_up; then
	prompt="$(<"$CACHED_EXCHANGE_FILE")"$'\n\n'"$prompt"
fi

printf '%s' "$prompt" | "${cmd[@]}" >"$out" 2>"$err" &
pid=$!

if [[ -t 1 ]]; then
	tput civis
	trap 'tput cnorm; kill "$pid" 2>/dev/null || true; printf "\n"; exit' INT TERM EXIT

	frames=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
	i=0
	while kill -0 "$pid" 2>/dev/null; do
		printf "\r%s thinking…" "${frames[i]}"
		i=$(((i + 1) % ${#frames[@]}))
		sleep 0.08
	done

	set +e
	wait "$pid"
	status=$?
	set -e

	printf "\r\033[K"
	tput cnorm
	trap - INT TERM EXIT
else
	set +e
	wait "$pid"
	status=$?
	set -e
fi

if [[ -s "$err" ]]; then
	cat "$err" >&2
fi

# pi print mode outputs plain text directly, no JSON parsing needed
result="$(cat "$out")"
error="$(grep -i 'error:' "$err" | head -n1 || true)"

if [[ -n "$error" ]]; then
	printf '%s\n' "$error" >&2
	rm -f "$out" "$err"
	exit 1
fi

if [[ -z "$result" ]]; then
	cat "$out"
	rm -f "$out" "$err"
	exit "${status:-1}"
fi

printf '%s\n' "$result" >"$cache_file"

if [[ -n "$pager" ]]; then
	$pager <<<"$result"
elif command -v bat >/dev/null && [[ -t 1 ]]; then
	bat --language markdown --paging never --style plain <<<"$result"
else
	printf '%s\n' "$result"
fi

rm -f "$out" "$err"
