#!/usr/bin/env bash

socket="$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock"
urgent_windows=" "
# Must match the #workspaces min-width in ironbar/style-*.css.
module_width=380
max_full_names=5
first_full=0
declare -A shown

workspace_states() {
	hyprctl -j --batch "workspaces ; monitors ; clients" | jq -rs \
		--arg urgent "$urgent_windows" --argjson first_full "$first_full" \
		--argjson width "$module_width" --argjson max_full "$max_full_names" '
		def shorten($limit): if length > $limit then .[:$limit - 1] + "…" else . end;
		# Upper bounds in px for a 10pt Myna character and the button margins in style-*.css.
		def label_width: (length * 6.45 | ceil) + (if endswith("…") then 5 else 0 end) + 14;

		. as [$workspaces, $monitors, $clients]
		| ($monitors | map({ key: "\(.activeWorkspace.id)", value: (if .focused then "current" else "visible" end) }) | from_entries) as $active
		| ($clients | map(select(.address as $address | $urgent | contains(" \($address) ")) | .workspace.id)) as $urgent_ids
		| { "1": "1:browse", "2": "2:code", "3": "3:learn" } as $main
		| [ range(1; 11) as $id
			| ($workspaces | map(select(.id == $id)) | first) as $workspace
			| ($workspace.name // $main["\($id)"]) as $name
			| select($name)
			| { id: $id, name: $name, state: (
				if $active["\($id)"] == "current" then "current"
				elif $urgent_ids | index($id) then "urgent"
				elif $active["\($id)"] then "visible"
				elif ($workspace.windows // 0) == 0 then "empty"
				else "open" end) } ] as $shown
		| ($shown | map(.state) | index("current") // 0) as $current
		| first(
			range($max_full; 0; -1) as $full
			| ([$first_full, $current] | min) as $first
			| ([$first, $current - $full + 1] | max) as $first
			| ([0, ([$first, ($shown | length) - $full] | min)] | max) as $first
			| range(20; 7; -1) as $limit
			| ($shown | to_entries | map(
				if .key >= $first and .key < $first + $full then .value.name | shorten($limit) else "\(.value.id)" end)) as $labels
			| select($labels | map(label_width) | add <= $width)
			| { $first, $labels }) as { $first, $labels }
		| "first\t\($first)",
			(range(1; 11) as $id
			| ($shown | map(.id) | index($id)) as $index
			| if $index then "\($id)\t\($shown[$index].state)\t\($labels[$index])" else "\($id)\thidden\t" end)'
}

update_workspace() {
	local id="$1" state="$2" name="$3" previous="${shown[$1]}" class
	[ "$previous" = "$state"$'\t'"$name" ] && return
	shown[$id]="$state"$'\t'"$name"
	if [ "${previous%%$'\t'*}" != "$state" ]; then
		for class in current visible urgent empty; do
			[ "$class" = "$state" ] || ironbar style remove-class workspaces "$class-$id"
		done
		case $state in current | visible | urgent | empty) ironbar style add-class workspaces "$state-$id" ;; esac
	fi
	[ -n "$name" ] && ironbar var set "ws-$id-name" "$name"
	ironbar var set "ws-$id" "$([ -n "$name" ] && echo true || echo false)"
}

render() {
	local id state name previous growing=()
	while IFS=$'\t' read -r id state name; do
		if [ "$id" = first ]; then
			first_full="$state"
			continue
		fi
		previous="${shown[$id]#*$'\t'}"
		if [ "${#name}" -gt "${#previous}" ]; then
			growing+=("$id" "$state" "$name")
		else
			update_workspace "$id" "$state" "$name"
		fi
	done < <(workspace_states) >/dev/null 2>&1
	set -- "${growing[@]}"
	while [ $# -gt 0 ]; do
		update_workspace "$1" "$2" "$3"
		shift 3
	done >/dev/null 2>&1
	echo
}

# Returns failure when the event does not affect the list.
handle_event() {
	local address
	case $1 in
	urgent\>\>*) urgent_windows+="0x${1#*>>} " ;;
	activewindowv2\>\>*)
		address="0x${1#*>>}"
		[[ $urgent_windows == *" $address "* ]] || return 1
		urgent_windows="${urgent_windows// $address / }"
		;;
	workspacev2\>\>* | focusedmonv2\>\>* | renameworkspace\>\>* | createworkspacev2\>\>* | destroyworkspacev2\>\>* | moveworkspacev2\>\>* | openwindow\>\>* | closewindow\>\>* | movewindowv2\>\>* | monitoraddedv2\>\>* | monitorremovedv2\>\>*) ;;
	*) return 1 ;;
	esac
}

render

socat -U - "UNIX-CONNECT:$socket" | while read -r event; do
	handle_event "$event" || continue
	while read -r -t 0.02 event; do
		handle_event "$event"
	done
	render
done
