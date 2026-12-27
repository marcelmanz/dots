#!/usr/bin/env bash

if pkill -x bemenu >/dev/null 2>&1; then
	exit 0
fi

switch_to_greeter() {
	busctl --system call org.freedesktop.DisplayManager \
		/org/freedesktop/DisplayManager/Seat0 \
		org.freedesktop.DisplayManager.Seat SwitchToGreeter
}

lock() {
	if [[ -n $RATSPACE_SOCKET ]]; then
		switch_to_greeter
	else
		hyprlock || loginctl lock-session
	fi
}

log_out() {
	if [[ -n $RATSPACE_SOCKET ]]; then
		ratspace detach
	elif [[ -n $HYPRLAND_INSTANCE_SIGNATURE ]]; then
		hyprctl dispatch 'hl.dsp.exit()'
	else
		loginctl terminate-session "$(loginctl show-seat seat0 -p ActiveSession --value)"
	fi
}

entries="Lock\nLock & Suspend\nLogout\nReboot\nShutdown\nSuspend"

selected=$(echo -e "$entries" | ~/scripts/themed-bemenu -p "power:" | awk '{print $0}')

[[ -z $selected ]] && exit

case "$selected" in
"Lock")
	lock
	;;
"Lock & Suspend")
	lock &
	disown
	sleep 1
	systemctl suspend
	;;
"Logout")
	log_out
	;;
"Suspend")
	systemctl suspend
	;;
"Reboot")
	exec systemctl reboot
	;;
"Shutdown")
	exec systemctl poweroff -i
	;;
esac
