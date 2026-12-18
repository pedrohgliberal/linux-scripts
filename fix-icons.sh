#!/usr/bin/env bash
# fix-icons.sh — rebuilds icon theme caches and refreshes Plasma so it
# picks up every icon in the theme.
#
# Usage:
#   fix-icons.sh              # fix the current KDE icon theme (+ its Light/Dark twin)
#   fix-icons.sh THEME...     # fix the named themes in ~/.local/share/icons
#   fix-icons.sh --all        # fix every theme in ~/.local/share/icons
#   fix-icons.sh --no-restart # don't restart plasmashell
set -euo pipefail

ICON_DIR="$HOME/.local/share/icons"
restart=1
themes=()

for arg in "$@"; do
  case "$arg" in
    --no-restart) restart=0 ;;
    --all) for d in "$ICON_DIR"/*/; do [[ -f "$d/index.theme" ]] && themes+=("$(basename "$d")"); done ;;
    -h|--help) sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) themes+=("$arg") ;;
  esac
done

if [[ ${#themes[@]} -eq 0 ]]; then
  current=$(kreadconfig6 --file kdeglobals --group Icons --key Theme 2>/dev/null || true)
  [[ -z "$current" ]] && { echo "Could not read current icon theme; pass a theme name." >&2; exit 1; }
  themes+=("$current")
  # Also fix the Light/Dark twin, if it exists
  for twin in "${current/Dark/Light}" "${current/Light/Dark}"; do
    [[ "$twin" != "$current" && -d "$ICON_DIR/$twin" ]] && themes+=("$twin")
  done
fi

# Icons a theme lacks, mapped to an existing icon in the same theme: "missing:existing"
ALIASES=(
  "brave-origin:brave-browser"
)

for t in "${themes[@]}"; do
  dir="$ICON_DIR/$t"
  if [[ ! -f "$dir/index.theme" ]]; then
    echo "skip: $t (no index.theme in $dir)" >&2
    continue
  fi

  for pair in "${ALIASES[@]}"; do
    missing=${pair%%:*} existing=${pair#*:}
    for sub in "$dir"/apps/*/; do
      [[ -L "${sub%/}" ]] && continue          # skip 16@2x-style symlinked dirs
      if [[ -e "$sub$existing.svg" && ! -e "$sub$missing.svg" ]]; then
        ln -s "$existing.svg" "$sub$missing.svg"
        echo "  linked $t/${sub#$dir/}$missing.svg -> $existing.svg"
      fi
    done
  done

  gtk-update-icon-cache -f -q "$dir"
  echo "rebuilt cache: $t"
done

rm -f "$HOME/.cache/icon-cache.kcache"
echo "cleared Plasma icon cache"

if [[ $restart -eq 1 ]] && pgrep -x plasmashell >/dev/null; then
  kquitapp6 plasmashell >/dev/null 2>&1 || true
  sleep 2
  kstart plasmashell >/dev/null 2>&1 &
  disown
  echo "restarted plasmashell"
fi
