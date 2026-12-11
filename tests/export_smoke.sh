#!/usr/bin/env bash
# Exports the sample game (main.tscn) with this Godot's installed export templates, runs the exported binary
# headless with tests/export_smoke.gd and exits 1 unless every starter effect spawns by id and finishes there and
# no trial pack (addons/anvilfx/trials/) went into the export.
# Usage: GODOT=/path/to/godot tests/export_smoke.sh   (Linux or macOS host; GODOT defaults to "godot")
# KEEP_EXPORT=1 keeps the exported build (its folder is printed) to look into a failure.
# Leaves nothing behind: a temporary export_presets.cfg replaces (and then restores) any of your own.
set -uo pipefail

GODOT="${GODOT:-godot}"
STEP_TIMEOUT="${STEP_TIMEOUT:-300}" # seconds per step; an export takes well under a minute
GAME_TIMEOUT="${GAME_TIMEOUT:-60}"  # seconds for the exported game; its check gives up after 15
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

timed() {
	if command -v timeout >/dev/null 2>&1; then timeout "$STEP_TIMEOUT" "$@"; else "$@"; fi
}

out="$(mktemp -d)"
presets="export_presets.cfg"
[ -f "$presets" ] && mv "$presets" "$out/own_presets.cfg"
restore() {
	rm -f "$presets"
	[ -f "$out/own_presets.cfg" ] && mv "$out/own_presets.cfg" "$presets"
	[ -n "${KEEP_EXPORT:-}" ] && echo "export kept in $out" || rm -rf "$out"
}
trap restore EXIT

case "$(uname -s)" in
Linux)
	arch="$(uname -m)"; [ "$arch" = aarch64 ] && arch=arm64
	platform="Linux"; target="$out/game.$arch"; binary="$target"
	options="binary_format/architecture=\"$arch\""
	;;
Darwin)
	platform="macOS"; target="$out/game.app"; binary="$target/Contents/MacOS/AnvilFX Starter VFX sample"
	options=$'binary_format/architecture="universal"\napplication/bundle_identifier="io.zlce.anvilfx.exportsmoke"\ncodesign/codesign=1\nnotarization/notarization=0'
	;;
*)
	echo "export smoke: no preset for $(uname -s)"; exit 1
	;;
esac

cat >"$presets" <<EOF
[preset.0]

name="Smoke"
platform="$platform"
runnable=false
export_filter="all_resources"
include_filter=""
exclude_filter=""
export_path=""

[preset.0.options]

$options
EOF

"$GODOT" --version
timed "$GODOT" --headless --path . --import >/dev/null 2>&1
if ! timed "$GODOT" --headless --path . --export-debug Smoke "$target" >"$out/export.log" 2>&1 || [ ! -e "$binary" ]; then
	echo "FAIL export ($platform): no binary at $binary. Are this Godot's export templates installed?"
	tail -20 "$out/export.log"
	exit 1
fi
echo "ok   exported $platform build"

# Trial packs (addons/anvilfx/trials/) are for the editor only: trial_export.gd leaves them out of every export.
# Their content is what must be missing: scenes, effect.json, scripts and the imported sheet textures. Their sheets'
# res:// paths may still be named in the pck's uid table (Godot keeps the uid of a skipped imported file), which
# carries no content.
trial_files="$out/trial_files.txt"
grep -h '^path=' addons/anvilfx/trials/*/*/*/*.import 2>/dev/null | sed 's/^path="res:\/\///; s/"$//' >"$trial_files"
find addons/anvilfx/trials -type f ! -name "*.import" ! -name "*.webp" ! -name "*.png" >>"$trial_files"
pck="$(find "$out" -name "*.pck" | head -1)"
[ -n "$pck" ] || pck="$binary"   # an embedded pck
while read -r file; do
	if LC_ALL=C grep -aqF "$file" "$pck"; then
		echo "FAIL the export holds trial pack file $file"
		exit 1
	fi
done <"$trial_files"
echo "ok   no trial pack in the export"

# Export templates take no --script: an override.cfg beside the binary adds the check as an autoload instead.
printf '[autoload]\n\nExportSmoke="*res://tests/export_smoke.gd"\n' >"$(dirname "$binary")/override.cfg"
log="$(STEP_TIMEOUT=$GAME_TIMEOUT timed "$binary" --headless 2>&1)"
code=$?
echo "$log" | grep -E "^(ok|FAIL):|export smoke:" | head -60
if [ $code -ne 0 ] || grep -qE "SCRIPT ERROR|Parse Error|Failed to load" <<<"$log"; then
	echo "FAIL exported game (exit $code). Its log:"
	echo "$log" | tail -40
	exit 1
fi
echo "ok   effects play in the exported game"
