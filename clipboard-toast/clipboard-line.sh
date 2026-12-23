#!/bin/sh
# Called by wl-paste --watch. Output: one line "state|text".
# state = data | sensitive | image ; empty output = no toast.

runtime_dir=${XDG_RUNTIME_DIR:-/tmp}
preview_dir="$runtime_dir/boesi-clipboard-toast"
umask 077

cleanup_previews() {
    for f in "$preview_dir"/clipboard-toast-preview-*; do
        [ -f "$f" ] && rm -f "$f"
    done
}

if [ "$1" = "--cleanup" ]; then
    cleanup_previews
    exit 0
fi

# Settings (passed as environment variables by the plugin).
show_image=${CLIPBOARD_TOAST_SHOW_IMAGE:-1}
hide_sensitive=${CLIPBOARD_TOAST_HIDE_SENSITIVE:-1}

types=$(wl-paste --list-types 2>/dev/null || true)

# Password-manager hint (wl-copy --sensitive, 1Password, KeePassXC, etc.).
case "$types" in
    *x-kde-passwordManagerHint*)
        if [ "$hide_sensitive" = "1" ] || [ "$hide_sensitive" = "true" ]; then
            printf 'sensitive|1\n'
            exit 0
        fi
        # hide_sensitive off: treat as normal content below.
        ;;
esac

# Prefer PNG, otherwise the first offered image type.
mime=""
old_ifs=$IFS
IFS='
'
for line in $types; do
    line=$(printf '%s' "$line" | tr -d '\r')
    case "$line" in
        image/png) mime=image/png; break ;;
        image/*)   [ -z "$mime" ] && mime=$line ;;
    esac
done
IFS=$old_ifs

if [ -n "$mime" ]; then
    if [ "$show_image" != "1" ] && [ "$show_image" != "true" ]; then
        printf 'image|0\n'
        exit 0
    fi

    # New path per copy (cache busting for ui.image).
    ts=$(date +%s%N)
    preview_dir="$runtime_dir/boesi-clipboard-toast"
    if ! mkdir -p "$preview_dir"; then
        printf 'image|0\n'
        exit 0
    fi
    chmod 700 "$preview_dir" 2>/dev/null || true
    preview="$preview_dir/clipboard-toast-preview-$ts-$$.png"
    tmp="$preview.tmp.$$"
    thumb="$preview.thumb.$$"

    if wl-paste -t "$mime" > "$tmp" 2>/dev/null && [ -s "$tmp" ]; then
        # Create a small preview (display is 104x72, 2x for sharpness).
        made=0
        if command -v gm >/dev/null 2>&1; then
            if gm convert "$tmp" -auto-orient -thumbnail '208x144>' "png:$thumb" 2>/dev/null && [ -s "$thumb" ]; then
                mv -f "$thumb" "$preview"
                made=1
            fi
        fi
        if [ "$made" -eq 0 ] && command -v ffmpeg >/dev/null 2>&1; then
            if ffmpeg -loglevel error -y -i "$tmp" -vf "scale='min(208,iw)':'min(144,ih)':force_original_aspect_ratio=decrease" "$thumb.png" </dev/null >/dev/null 2>&1 && [ -s "$thumb.png" ]; then
                mv -f "$thumb.png" "$preview"
                made=1
            else
                rm -f "$thumb.png"
            fi
        fi
        # Fallback: use the original image (ui.image scales it down).
        if [ "$made" -eq 0 ]; then
            mv -f "$tmp" "$preview"
        else
            rm -f "$tmp"
        fi
        rm -f "$thumb" "$thumb.png"
        printf 'image|%s\n' "$preview"
    else
        rm -f "$tmp" "$thumb" "$thumb.png"
        printf 'image|0\n'   # no path -> text fallback
    fi
    exit 0
fi

content=$(cat)
[ -z "$content" ] && exit 0   # empty clipboard -> no toast

# Limit to 2000 chars; final trimming happens in the controller (live setting).
preview_text=$(printf '%s' "$content" \
    | tr '\n\r\t' '   ' \
    | tr -s ' ' \
    | cut -c1-2000)
printf 'data|%s\n' "$preview_text"
