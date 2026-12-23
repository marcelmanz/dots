#!/usr/bin/env bash

case "$1" in
    up)
        pamixer -i 5 --allow-boost --set-limit 125 --get-volume > "$XDG_RUNTIME_DIR/wob-volume.sock"
        ;;
    down)
        pamixer -d 5 --allow-boost --get-volume > "$XDG_RUNTIME_DIR/wob-volume.sock"
        ;;
esac
