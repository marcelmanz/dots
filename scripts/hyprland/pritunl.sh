#!/usr/bin/env bash

module_name="pritunl"
selected_file="${XDG_CACHE_HOME:-$HOME/.cache}/pritunl-selected"
poll_seconds=3

profiles() {
	pritunl-client list -j 2>/dev/null | jq -r '.[] | [.id, .name, .run_state] | @tsv'
}

profile_id() {
	profiles | awk -F'\t' -v name="$1" '$2 == name { print $1; exit }'
}

active_profile() {
	profiles | awk -F'\t' '$3 == "Active" { print $2; exit }'
}

selected_profile() {
	selected=$(cat "$selected_file" 2>/dev/null)
	[ -z "$selected" ] && selected=$(profiles | awk -F'\t' 'NR == 1 { print $2 }')
	echo "$selected"
}

notify() {
	notify-send -t 1500 -a "Pritunl" -h string:x-canonical-private-synchronous:pritunl "󰒃  $1"
}

start_profile() {
	pritunl-client start "$(profile_id "$1")" >/dev/null 2>&1 && status="$1 connecting" || status="$1 failed"
}

stop_profile() {
	pritunl-client stop "$(profile_id "$1")" >/dev/null 2>&1 && status="$1 disconnected" || status="$1 failed"
}

print_status() {
	if [ -n "$(active_profile)" ]; then
		ironbar style add-class "$module_name" connected >/dev/null 2>&1
	else
		ironbar style remove-class "$module_name" connected >/dev/null 2>&1
	fi

	echo "󰒃"
}

toggle() {
	profile=$(active_profile)

	if [ -n "$profile" ]; then
		echo "$profile" >"$selected_file"
		stop_profile "$profile"
	else
		profile=$(selected_profile)
		[ -z "$profile" ] && notify "no profiles" && return
		start_profile "$profile"
		setsid -f sh -c 'for _ in $(seq 60); do pritunl-client list -j 2>/dev/null | jq -e --arg name "$1" ".[] | select(.name == \$name and .run_state == \"Active\")" >/dev/null && break; sleep 1; done; pritunl-ssh renew' sh "$profile" >/dev/null 2>&1
	fi

	notify "$status"
}

switch_profile() {
	profile="$1"
	current=$(active_profile)
	ironbar bar main hide-popup >/dev/null 2>&1
	echo "$profile" >"$selected_file"

	if [ "$profile" = "$current" ]; then
		stop_profile "$profile"
	else
		[ -n "$current" ] && stop_profile "$current"
		start_profile "$profile"
	fi

	notify "$status"
}

select_profile() {
	pkill -x bemenu >/dev/null 2>&1 && return

	current=$(active_profile)
	choice=$(profiles | cut -f2 |
		awk -v current="$current" '{ print ($0 == current ? "[x] " : "[ ] ") $0 }' |
		~/scripts/themed-bemenu -p "pritunl:")
	[ -z "$choice" ] && return

	switch_profile "${choice:4}"
}

print_entry() {
	width=$(profiles | awk -F'\t' 'length($2) > w { w = length($2) } END { print w }')

	if [ "$(active_profile)" = "$1" ]; then
		printf '[x] %-*s\n' "$width" "$1"
	else
		printf '[ ] %-*s\n' "$width" "$1"
	fi
}

if [ "$1" = "toggle" ]; then
	toggle
	exit
fi

if [ "$1" = "select" ]; then
	select_profile
	exit
fi

if [ "$1" = "switch" ]; then
	switch_profile "$2"
	exit
fi

if [ "$1" = "entry" ]; then
	while true; do
		print_entry "$2"
		sleep "$poll_seconds"
	done
fi

while true; do
	print_status
	sleep "$poll_seconds"
done
