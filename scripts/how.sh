#!/usr/bin/env bash
set -euo pipefail

LIB_DIR="$(dirname "$(readlink -f "$0")")/lib"
source "$LIB_DIR/rbw-secrets.sh"

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/how"
CACHE_DIR="$STATE_DIR/cache"
# For quick how queries, speed matters more than max capability
model="hf:deepseek-ai/DeepSeek-V4.1-Flash"

terminal_session_id() {
	local stat fields leader
	stat="$(<"/proc/$$/stat")"
	read -ra fields <<<"${stat##*) }"
	leader="${fields[3]}"
	stat="$(cat "/proc/$leader/stat" 2>/dev/null || true)"
	read -ra fields <<<"${stat##*) }"
	printf '%s-%s' "$leader" "${fields[19]:-0}"
}

in_background=false
if [[ -n "${HOW_BACKGROUND_CONVERSATION:-}" ]]; then
	in_background=true
	CONVERSATION_DIR="$HOW_BACKGROUND_CONVERSATION"
	unset HOW_BACKGROUND_CONVERSATION
else
	CONVERSATION_DIR="${XDG_RUNTIME_DIR:-$STATE_DIR}/how/$(terminal_session_id)"
fi
CURRENT_SESSION_FILE="$CONVERSATION_DIR/current-session"
PENDING_CONTEXT_FILE="$CONVERSATION_DIR/pending-context.md"
LAST_QUESTION_FILE="$CONVERSATION_DIR/last-question"
LAST_ANSWER_FILE="$CONVERSATION_DIR/last-answer.md"
RUNNING_FILE="$CONVERSATION_DIR/running-$$"
mkdir -p "$CACHE_DIR" "$CONVERSATION_DIR"

new_conversation=false
no_cache=false
background=false
show_last=false
allow_commands=false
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
	--bg)
		background=true
		shift
		;;
	--yes | -y)
		allow_commands=true
		shift
		;;
	--last)
		show_last=true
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

render_markdown() {
	if command -v bat >/dev/null && [[ -t 1 ]]; then
		bat --language markdown --paging never --style plain
	else
		cat
	fi
}

show_answer() {
	if [[ -n "$pager" ]]; then
		$pager <<<"$1"
	else
		render_markdown <<<"$1"
	fi
}

add_pending_context() {
	printf '%s\n\n' "$1" >>"$PENDING_CONTEXT_FILE"
}

add_pending_exchange() {
	add_pending_context $'Earlier I asked:\n\n'"$q"$'\n\nYou answered:\n\n'"$1"
}

first_shell_block() {
	awk '
		/^[[:space:]]*```/ {
			if (in_block && is_shell) exit
			in_block = !in_block
			is_shell = in_block && /```(bash|sh|shell)[[:space:]]*$/
			next
		}
		is_shell { sub(/^[[:space:]]*\$ /, ""); print }
	' <<<"$1"
}

run_command() {
	local command="$1" log status=0 output
	log="$(mktemp)"
	SHELL="$BASH" script -qefc "$command" "$log" || status=$?
	output="$(sed -e '1d' -e '/^Script done on /d' -e 's/\x1b\[[0-9;?]*[ -\/]*[@-~]//g' -e 's/\x1b\][^\x07\x1b]*\(\x07\|\x1b\\\)//g' -e 's/\r//g' "$log" | tail -n 200 | tail -c 8000)"
	rm -f "$log"
	add_pending_context $'I ran:\n\n'"$command"$'\n\nIt exited with status '"$status"$' and printed:\n\n'"$output"
	[[ $status -eq 0 ]] || printf '✗ exit %s\n' "$status"
	return "$status"
}

offer_to_run() {
	local command key script_file
	[[ -t 0 && -t 1 && -z "$pager" ]] || return 0
	command="$(first_shell_block "$1")"
	[[ -n "${command//[[:space:]]/}" ]] || return 0
	[[ "${command//[$'\n\t']/}" != *[[:cntrl:]]* ]] || return 0

	while read -rsn1 -t 0.01; do :; done
	printf '\n%s\nrun it? [y/N/e] ' "$command"
	read -rsn1 key || key=""
	case "$key" in
	y | Y)
		printf 'y\n'
		;;
	e | E)
		printf 'e\n'
		if [[ "$command" == *$'\n'* ]]; then
			script_file="$(mktemp --suffix .sh)"
			printf '%s\n' "$command" >"$script_file"
			${EDITOR:-vi} "$script_file"
			command="$(<"$script_file")"
			rm -f "$script_file"
		else
			read -rei "$command" -p '$ ' command
		fi
		[[ -n "${command//[[:space:]]/}" ]] || return 0
		;;
	*)
		printf 'n\n'
		return 0
		;;
	esac
	run_command "$command"
}

if $show_last; then
	for running_file in "$CONVERSATION_DIR"/running-*; do
		if [[ -f "$running_file" ]] && kill -0 "${running_file##*-}" 2>/dev/null; then
			printf 'still working on: %s\n' "$(<"$running_file")" >&2
		fi
	done
	if [[ ! -f "$LAST_ANSWER_FILE" ]]; then
		echo "No answer yet in this terminal" >&2
		exit 1
	fi
	last_answer="$(<"$LAST_ANSWER_FILE")"
	show_answer "> $(<"$LAST_QUESTION_FILE")"$'\n\n'"$last_answer"
	offer_to_run "$last_answer"
	exit
fi

if $new_conversation; then
	rm -f "$CONVERSATION_DIR"/*.jsonl "$CONVERSATION_DIR"/running-* "$CURRENT_SESSION_FILE" "$PENDING_CONTEXT_FILE"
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

if $background; then
	load_rbw_secret SYNTHETIC_API_KEY 'synthetic.new api-key'
	background_args=()
	! $no_cache || background_args+=(--no-cache)
	! $allow_commands || background_args+=(--yes)
	HOW_BACKGROUND_CONVERSATION="$CONVERSATION_DIR" setsid "$0" "${background_args[@]}" <<<"$q" >/dev/null 2>&1 &
	printf '%s\n' "$q" >"$CONVERSATION_DIR/running-$!"
	echo "asking in the background, read the answer with: how --last"
	exit 0
fi

notify() {
	local body="${2:0:300}"
	body="${body//&/&amp;}"
	body="${body//</&lt;}"
	notify-send --app-name how -- "$1" "$body" 2>/dev/null || true
}

fail() {
	printf '%s\n' "$1" >&2
	! $in_background || notify "how failed: ${q:0:80}" "$1"
	exit 1
}

finish() {
	printf '%s\n' "$q" >"$LAST_QUESTION_FILE"
	printf '%s\n' "$1" >"$LAST_ANSWER_FILE"
	! $in_background || notify "how: ${q:0:80}" "$1"
}

is_follow_up=false
cache_key="$model"$'\n'"$q"
if [[ -f "$CURRENT_SESSION_FILE" || -f "$PENDING_CONTEXT_FILE" ]]; then
	is_follow_up=true
	cache_key="$CONVERSATION_DIR"$'\n'"$q"
fi

query_hash="$(printf '%s' "$cache_key" | sha256sum | cut -d' ' -f1)"
cache_file="$CACHE_DIR/$query_hash"

if [[ -f "$cache_file" ]] && ! $is_follow_up && ! $no_cache; then
	result="$(<"$cache_file")"
	add_pending_exchange "$result"
	finish "$result"
	show_answer "$result"
	offer_to_run "$result"
	exit
fi

show_status=false
stream_answer=false
if [[ -t 1 ]]; then
	show_status=true
	[[ -n "$pager" ]] || stream_answer=true
fi

work_dir="$(mktemp -d)"
pi_pid=""
answered=false

cleanup() {
	trap '' INT TERM HUP
	[[ -z "$pi_pid" ]] || kill "$pi_pid" 2>/dev/null || true
	if ! $answered && [[ -f "$work_dir/context" ]]; then
		cat "$PENDING_CONTEXT_FILE" >>"$work_dir/context" 2>/dev/null || true
		mv "$work_dir/context" "$PENDING_CONTEXT_FILE"
	fi
	rm -rf "$work_dir"
	rm -f "$RUNNING_FILE"
	if $show_status; then
		printf '\r\033[K'
		tput cnorm
	fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

load_rbw_secret SYNTHETIC_API_KEY 'synthetic.new api-key'

export HOW_APPROVAL_DIR="$work_dir/approvals"
mkdir "$HOW_APPROVAL_DIR"
cmd=(pi -ne -e "$LIB_DIR/how-approval.ts" --provider synthetic --model "$model" --exclude-tools "edit,write" --session-dir "$CONVERSATION_DIR" --mode json -p)
parent_session=""
if [[ -f "$CURRENT_SESSION_FILE" ]]; then
	parent_session="$(<"$CURRENT_SESSION_FILE")"
	cmd+=(--fork "$parent_session")
fi

prompt='Answer concisely in Markdown, without wrapping the whole answer in a code block.
You can run shell commands with the bash tool, but I have to approve each one, so only run what you need to check the facts or what I explicitly ask for. Keep them short, quick and read-only: no fetching or other slow network calls, since they are stopped after 30 seconds. Never change anything I did not ask you to.
When I ask how to do something, put the one command you recommend in a ```bash block instead of running it.'
if [[ -f "$PENDING_CONTEXT_FILE" ]]; then
	mv "$PENDING_CONTEXT_FILE" "$work_dir/context"
	prompt+=$'\n\n'"$(<"$work_dir/context")"
fi
prompt+=$'\n\n'"$q"

printf '%s\n' "$q" >"$RUNNING_FILE"
printf '%s' "$prompt" >"$work_dir/prompt"
mkfifo "$work_dir/events"
setsid "${cmd[@]}" <"$work_dir/prompt" >"$work_dir/events" 2>"$work_dir/err" &
pi_pid=$!

exec {events}< <(exec jq --unbuffered -Rr '
	def one_line: gsub("[[:cntrl:]]+"; " ");
	fromjson?
	| if .type == "session" then ["session", .id]
	elif .type == "message_update" and .assistantMessageEvent.type == "text_delta" then
		["text", .assistantMessageEvent.delta]
	elif .type == "message_end" and .message.role == "assistant" then
		if .message.errorMessage then ["error", .message.errorMessage]
		else ["answer", ([.message.content[] | select(.type == "text").text] | join(""))] end
	elif .type == "tool_execution_start" then
		["tool_start", .toolCallId,
			(if .toolName == "bash" then .args.command
			else .toolName + " " + ([.args | .. | strings] | first // "") end | one_line),
			(if .toolName == "read" then "" elif .toolName == "bash" then .args.command
			else .toolName + " " + (.args | tostring) end | gsub("[^[:print:]\n\t]"; "?"))]
	elif .type == "tool_execution_end" then
		[(if .isError then "tool_failed" else "tool_done" end), .toolCallId]
	else empty end
	| @tsv
' <"$work_dir/events")

frames=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
columns="$(tput cols 2>/dev/null || echo 80)"
status_text="thinking…"
status_since=$SECONDS
declare -A tool_labels=()
declare -A denied_tools=()
session_id=""
result=""
error=""
unfinished_line=""
block=""
in_fence=false
trace_shown=false

print_block() {
	if $stream_answer && [[ -n "${block//[[:space:]]/}" ]]; then
		printf '\r\033[K'
		! $trace_shown || printf '\n'
		trace_shown=false
		printf '%s' "$block" | render_markdown
	fi
	block=""
}

add_text() {
	local line
	unfinished_line+="$1"
	while [[ "$unfinished_line" == *$'\n'* ]]; do
		line="${unfinished_line%%$'\n'*}"
		unfinished_line="${unfinished_line#*$'\n'}"
		block+="$line"$'\n'
		if [[ "$line" =~ ^[[:space:]]*(\`\`\`|~~~) ]]; then
			if $in_fence; then in_fence=false; else in_fence=true; fi
		elif ! $in_fence && [[ -z "${line//[[:space:]]/}" ]]; then
			print_block
		fi
	done
}

end_text() {
	[[ -z "$unfinished_line" ]] || block+="$unfinished_line"$'\n'
	unfinished_line=""
	in_fence=false
	print_block
}

set_status() {
	[[ "$status_text" == "$1" ]] || status_since=$SECONDS
	status_text="$1"
}

decide_approval() {
	local id="$1" command="$2" key="" line rows=1 decision=deny
	if $allow_commands; then
		decision=allow
	elif $show_status && : 2>/dev/null </dev/tty; then
		while read -rsn1 -t 0.01 </dev/tty; do :; done
		printf '\r\033[K%s\nallow it? [y/N/a] ' "$command"
		read -rsn1 key </dev/tty || key=""
		while IFS= read -r line; do
			line="${line//$'\t'/        }"
			rows=$((rows + 1 + (${#line} > 0 ? (${#line} - 1) / columns : 0)))
		done <<<"$command"
		printf '\r\033[%sA\033[J' "$((rows - 1))"
		case "$key" in
		y | Y) decision=allow ;;
		a | A)
			decision=allow
			allow_commands=true
			;;
		esac
	fi
	[[ "$decision" == allow ]] || denied_tools[$id]=true
	printf '%s\n' "$decision" >"$work_dir/decision"
	mv "$work_dir/decision" "$HOW_APPROVAL_DIR/${id//[^A-Za-z0-9_-]/_}"
}

show_tool_result() {
	if $show_status; then
		if [[ -n "${denied_tools[$2]:-}" ]]; then
			printf '\r\033[K%s\n' "- not run: ${tool_labels[$2]:0:columns-12}"
		else
			printf '\r\033[K%s %s\n' "$1" "${tool_labels[$2]:0:columns-3}"
		fi
		trace_shown=true
	fi
	unset 'tool_labels[$2]'
	local label newest="thinking…"
	for label in "${tool_labels[@]}"; do newest="$label"; done
	set_status "$newest"
}

handle_event() {
	local kind value label command
	IFS=$'\t' read -r kind value label command <<<"$1"
	printf -v value '%b' "$value"
	printf -v label '%b' "$label"
	printf -v command '%b' "$command"
	case "$kind" in
	session) session_id="$value" ;;
	text) add_text "$value" ;;
	answer)
		end_text
		result="$value"
		error=""
		;;
	error)
		end_text
		error="$value"
		;;
	tool_start)
		tool_labels[$value]="$label"
		[[ -z "$command" ]] || decide_approval "$value" "$command"
		set_status "$label"
		;;
	tool_done) show_tool_result ✓ "$value" ;;
	tool_failed) show_tool_result ✗ "$value" ;;
	esac
}

! $show_status || tput civis
partial_event=""
while true; do
	if IFS= read -r -t 0.08 -u "$events" chunk; then
		handle_event "$partial_event$chunk"
		partial_event=""
	elif [[ $? -gt 128 ]]; then
		partial_event+="$chunk"
	else
		break
	fi
	if $show_status; then
		status_line="$status_text"
		((SECONDS - status_since < 3)) || status_line="$((SECONDS - status_since))s $status_text"
		printf '\r\033[K%s %s' "${frames[${EPOCHREALTIME//[.,]/} / 80000 % ${#frames[@]}]}" "${status_line:0:columns-3}"
	fi
done
exec {events}<&-

status=0
wait "$pi_pid" || status=$?
pi_pid=""

if $show_status; then
	printf '\r\033[K'
	tput cnorm
	show_status=false
fi

if [[ -s "$work_dir/err" ]]; then
	cat "$work_dir/err" >&2
fi

[[ -z "$error" ]] || fail "$error"
[[ -n "$result" ]] || fail "No answer from pi (exit status $status)"
answered=true

if [[ -f "$RUNNING_FILE" ]]; then
	if [[ "$(cat "$CURRENT_SESSION_FILE" 2>/dev/null || true)" == "$parent_session" ]]; then
		printf '%s\n' "$session_id" >"$CURRENT_SESSION_FILE"
	else
		add_pending_exchange "$result"
	fi
fi

printf '%s\n' "$result" >"$cache_file"
finish "$result"

if ! $stream_answer; then
	show_answer "$result"
fi
rm -f "$RUNNING_FILE"
offer_to_run "$result"
