#!/bin/sh
# Black-box tests for clipboard-line.sh using stub wl-paste and image tools.
set -eu

script_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
plugin_dir=$(dirname -- "$script_dir")
helper="$plugin_dir/clipboard-line.sh"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/clipboard-toast-tests.XXXXXX")
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

mkdir -p "$tmp/bin" "$tmp/runtime/boesi-clipboard-toast"
export XDG_RUNTIME_DIR="$tmp/runtime"
export TEST_TYPES=""
export TEST_CONTENT=""
export TEST_IMAGE_CONTENT="image-bytes"
export TEST_WL_FAIL=0

cat > "$tmp/bin/wl-paste" <<'STUB'
#!/bin/sh
case "$1" in
    --list-types) printf '%s\n' "$TEST_TYPES" ;;
    -t) [ "${TEST_WL_FAIL:-0}" = 0 ] || exit 1; printf '%s' "$TEST_IMAGE_CONTENT" ;;
    *) [ "${TEST_WL_FAIL:-0}" = 0 ] || exit 1; printf '%s' "$TEST_CONTENT" ;;
esac
STUB
chmod +x "$tmp/bin/wl-paste"
PATH="$tmp/bin:$PATH"
export PATH

passed=0
failed=0

check() {
    name=$1
    expected=$2
    actual=$3
    if [ "$actual" = "$expected" ]; then
        printf 'ok - %s\n' "$name"
        passed=$((passed + 1))
    else
        printf 'not ok - %s\n  expected: <%s>\n  actual:   <%s>\n' "$name" "$expected" "$actual" >&2
        failed=$((failed + 1))
    fi
}

run_helper() { printf '%s' "$TEST_CONTENT" | sh "$helper"; }

TEST_TYPES=text/plain
TEST_CONTENT='hello clipboard'
export TEST_TYPES TEST_CONTENT
check 'plain text is emitted' 'data|hello clipboard' "$(run_helper)"

TEST_CONTENT=$(printf 'one\ntwo\tthree\rfour')
export TEST_CONTENT
check 'text is flattened to one line' 'data|one two three four' "$(run_helper)"

TEST_CONTENT=''
export TEST_CONTENT
check 'empty clipboard emits nothing' '' "$(run_helper)"

TEST_CONTENT=$(awk 'BEGIN { for (i = 0; i < 2005; i++) printf "x" }')
export TEST_CONTENT
actual=$(run_helper)
check 'text is capped at 2000 characters' 2000 "$(printf '%s' "$actual" | cut -d '|' -f 2 | tr -d '\n' | wc -c | tr -d ' ')"

TEST_TYPES=$(printf 'text/plain\nx-kde-passwordManagerHint')
TEST_CONTENT='do-not-leak-this'
export TEST_TYPES TEST_CONTENT
CLIPBOARD_TOAST_HIDE_SENSITIVE=1
export CLIPBOARD_TOAST_HIDE_SENSITIVE
check 'sensitive clipboard is masked by default' 'sensitive|1' "$(run_helper)"

CLIPBOARD_TOAST_HIDE_SENSITIVE=0
export CLIPBOARD_TOAST_HIDE_SENSITIVE
check 'sensitive clipboard can be shown when configured' 'data|do-not-leak-this' "$(run_helper)"

TEST_TYPES=$(printf 'image/jpeg\nimage/png')
TEST_CONTENT=''
export TEST_TYPES TEST_CONTENT
unset CLIPBOARD_TOAST_HIDE_SENSITIVE
output=$(run_helper)
case "$output" in
    image\|*/clipboard-toast-preview-*.png)
        path=${output#image|}
        check 'image data creates and reports a preview file' yes "$([ -s "$path" ] && printf yes || printf no)"
        check 'preview file is owner-only' 600 "$(stat -c '%a' "$path")"
        ;;
    *) check 'image data creates and reports a preview file' 'image|<preview-path>' "$output" ;;
esac

TEST_TYPES='image/jpeg'
CLIPBOARD_TOAST_SHOW_IMAGE=0
export CLIPBOARD_TOAST_SHOW_IMAGE
check 'disabled image preview emits image marker only' 'image|0' "$(run_helper)"

CLIPBOARD_TOAST_SHOW_IMAGE=1
TEST_WL_FAIL=1
export CLIPBOARD_TOAST_SHOW_IMAGE TEST_WL_FAIL
check 'failed image read emits image marker without a path' 'image|0' "$(run_helper)"

printf stale > "$tmp/runtime/boesi-clipboard-toast/clipboard-toast-preview-stale.png"
printf keep > "$tmp/runtime/boesi-clipboard-toast/unrelated.png"
sh "$helper" --cleanup
cleanup_result=no:yes
if [ -e "$tmp/runtime/boesi-clipboard-toast/clipboard-toast-preview-stale.png" ]; then
    cleanup_result=yes:yes
fi
if [ ! -e "$tmp/runtime/boesi-clipboard-toast/unrelated.png" ]; then
    cleanup_result=no:no
fi
check 'cleanup removes only plugin preview files' no:yes "$cleanup_result"

read_toml_value() {
    awk -F '=' -v key="$2" '
        $1 ~ "^[[:space:]]*" key "[[:space:]]*$" {
            val = substr($0, index($0, "=") + 1)
            gsub(/^[[:space:]]*"|"[[:space:]]*$/, "", val)
            print val
            exit
        }
    ' "$1"
}

read_catalog_version() {
    awk -F '=' -v target_id="$2" '
        /^[[:space:]]*\[\[plugin\]\][[:space:]]*$/ {
            if (in_block && id == target_id && ver != "") {
                print ver
                found = 1
                exit
            }
            in_block = 1
            id = ""
            ver = ""
            next
        }
        in_block && $1 ~ /^[[:space:]]*id[[:space:]]*$/ {
            val = substr($0, index($0, "=") + 1)
            gsub(/^[[:space:]]*"|"[[:space:]]*$/, "", val)
            id = val
        }
        in_block && $1 ~ /^[[:space:]]*version[[:space:]]*$/ {
            val = substr($0, index($0, "=") + 1)
            gsub(/^[[:space:]]*"|"[[:space:]]*$/, "", val)
            ver = val
        }
        END {
            if (!found && in_block && id == target_id && ver != "") {
                print ver
            }
        }
    ' "$1"
}

plugin_id=$(read_toml_value "$plugin_dir/plugin.toml" id)
plugin_version=$(read_toml_value "$plugin_dir/plugin.toml" version)
readme_version=$(awk -F '|' '/^\|[[:space:]]*Version[[:space:]]*\|/ { val = $3; gsub(/^[[:space:]]+|[[:space:]]+$/, "", val); print val; exit }' "$plugin_dir/README.md")

check 'plugin.toml defines a version' yes "$([ -n "$plugin_version" ] && printf yes || printf no)"
check 'README version matches plugin.toml' "$plugin_version" "$readme_version"

repo_root=$(dirname -- "$plugin_dir")
catalog="$repo_root/catalog.toml"
if [ -f "$catalog" ]; then
    catalog_version=$(read_catalog_version "$catalog" "$plugin_id")
    if [ -n "$catalog_version" ]; then
        check 'catalog.toml version matches plugin.toml' "$plugin_version" "$catalog_version"
    fi
fi

printf '\n%d passed, %d failed\n' "$passed" "$failed"
[ "$failed" -eq 0 ]
