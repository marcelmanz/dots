#!/usr/bin/env bash

module_name="vpn"
default_vpn="WS VPN (Backup)"
last_vpn_file="${XDG_CACHE_HOME:-$HOME/.cache}/vpn-last"

active_vpn() {
	nmcli -t -f NAME,TYPE connection show --active | awk -F: '$2 == "vpn" || $2 == "wireguard" { print $1; exit }'
}

print_status() {
	if [ -n "$(active_vpn)" ]; then
		ironbar style add-class "$module_name" connected >/dev/null 2>&1
	else
		ironbar style remove-class "$module_name" connected >/dev/null 2>&1
	fi

	echo "󰖂"
}

toggle() {
	vpn=$(active_vpn)

	if [ -n "$vpn" ]; then
		echo "$vpn" >"$last_vpn_file"
		nmcli connection down "$vpn" >/dev/null && status="$vpn disconnected"
	else
		vpn=$(cat "$last_vpn_file" 2>/dev/null)
		vpn="${vpn:-$default_vpn}"
		nmcli connection up "$vpn" >/dev/null && status="$vpn connected"
	fi

	notify-send -t 1500 -a "VPN" -h string:x-canonical-private-synchronous:vpn "󰖂  ${status:-$vpn failed}"
}

switch_vpn() {
	vpn="$1"
	current=$(active_vpn)
	ironbar bar main hide-popup >/dev/null 2>&1
	echo "$vpn" >"$last_vpn_file"

	if [ "$vpn" = "$current" ]; then
		nmcli connection down "$vpn" >/dev/null && status="$vpn disconnected"
	else
		[ -n "$current" ] && nmcli connection down "$current" >/dev/null
		nmcli connection up "$vpn" >/dev/null && status="$vpn connected"
	fi

	notify-send -t 1500 -a "VPN" -h string:x-canonical-private-synchronous:vpn "󰖂  ${status:-$vpn failed}"
}

select_vpn() {
	pkill -x bemenu >/dev/null 2>&1 && return

	current=$(active_vpn)
	choice=$(nmcli -t -f NAME,TYPE connection show |
		awk -F: '$2 == "vpn" || $2 == "wireguard" { print $1 }' |
		awk -v current="$current" '{ print ($0 == current ? "[x] " : "[ ] ") $0 }' |
		~/scripts/themed-bemenu -p "vpn:")
	[ -z "$choice" ] && return

	switch_vpn "${choice:4}"
}

print_entry() {
	width=$(nmcli -t -f NAME,TYPE connection show | awk -F: '($2 == "vpn" || $2 == "wireguard") && length($1) > w { w = length($1) } END { print w }')

	if [ "$(active_vpn)" = "$1" ]; then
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
	select_vpn
	exit
fi

if [ "$1" = "switch" ]; then
	switch_vpn "$2"
	exit
fi

if [ "$1" = "entry" ]; then
	print_entry "$2"
	nmcli monitor | while read -r _; do
		print_entry "$2"
	done
	exit
fi

print_status

nmcli monitor | while read -r _; do
	print_status
done
