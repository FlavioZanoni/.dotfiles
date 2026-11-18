#!/bin/sh
# Screen recording toggle. First press: pick "Seleção" (slurp region) or a
# whole monitor in rofi and start recording. Second press: stop, notify and
# put the file on the clipboard (as a file URI, so it pastes into chat apps).
#
# Uses gpu-screen-recorder (NVENC/VAAPI), so encoding costs almost no CPU.
# Set AUDIO=1 to also capture desktop audio.

AUDIO=${AUDIO:-0}
dir="$(xdg-user-dir VIDEOS 2>/dev/null || echo "$HOME/Videos")/Recordings"
state="${XDG_RUNTIME_DIR:-/tmp}/screenrecord"
theme="$HOME/.config/hypr/rofi.rasi"

# --- stop if already recording -------------------------------------------
if [ -f "$state.pid" ] && kill -0 "$(cat "$state.pid")" 2>/dev/null; then
    pid=$(cat "$state.pid")
    file=$(cat "$state.file")
    kill -INT "$pid"
    # Wait for the muxer to finalize the file.
    while kill -0 "$pid" 2>/dev/null; do sleep 0.1; done
    rm -f "$state.pid" "$state.file"
    printf 'file://%s\n' "$file" | wl-copy -t text/uri-list
    notify-send -a screenrecord -i media-record "Gravação salva" "$file"
    exit 0
fi

# --- pick what to record --------------------------------------------------
monitors=$(hyprctl monitors -j | jq -r '.[] | "Tela inteira: \(.name)  (\(.width)x\(.height) · \(.description))"')
choice=$(printf 'Seleção\n%s\n' "$monitors" |
    rofi -dmenu -i -p "Gravar" -theme "$theme") || exit 0

case "$choice" in
    Seleção)
        geom=$(slurp -b 000000a0 -f '%wx%h+%x+%y') || exit 0
        # NVENC rejects frames below ~145x49 (H.264), so refuse tiny areas
        # (e.g. a click without dragging) instead of failing cryptically.
        w=${geom%%x*} rest=${geom#*x} h=${rest%%+*}
        if [ "$w" -lt 160 ] || [ "$h" -lt 64 ]; then
            notify-send -a screenrecord "Seleção muito pequena" "${w}x${h}, mínimo 160x64"
            exit 1
        fi
        target="-w $geom"
        ;;
    "Tela inteira: "*)
        mon=${choice#Tela inteira: }
        mon=${mon%% *}
        target="-w $mon"
        ;;
    *) exit 0 ;;
esac

mkdir -p "$dir"
file="$dir/rec-$(date +%Y-%m-%d_%H-%M-%S).mp4"
audio=""
[ "$AUDIO" = 1 ] && audio="-a default_output"

# shellcheck disable=SC2086
gpu-screen-recorder $target -f 60 -c mp4 -k h264 -q high -cursor yes $audio -o "$file" \
    >"$state.log" 2>&1 &
pid=$!
sleep 0.5
if ! kill -0 "$pid" 2>/dev/null; then
    notify-send -u critical -a screenrecord "Falha ao gravar" "$(tail -n 3 "$state.log")"
    exit 1
fi
echo "$pid" >"$state.pid"
echo "$file" >"$state.file"
notify-send -a screenrecord -i media-record -t 2000 "Gravando…" "Aperte de novo para parar"
