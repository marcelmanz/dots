#!/usr/bin/env bash

if [ "$1" = "hide" ] || { [ -z "$1" ] && [ "$(hyprctl submap)" = "music" ]; }; then
	~/scripts/hyprland/media-module close
	hyprctl dispatch 'hl.dsp.submap("reset")' >/dev/null
else
	~/scripts/hyprland/media-module open
	hyprctl dispatch 'hl.dsp.submap("music")' >/dev/null
fi
