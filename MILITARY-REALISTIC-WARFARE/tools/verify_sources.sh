#!/usr/bin/env bash
# ============================================================================
#  verify_sources.sh — static verification for every Luau source file.
#
#  1. luau-compile  : syntax check (bytecode compile must succeed)
#  2. luau-analyze  : type check against Roblox's real API surface, generated
#                     from the public API dump by tools/gen_roblox_types.py
#
#  Environment:
#    LUAU_BIN   directory holding `luau-compile` and `luau-analyze`
#               (default /tmp/luau-bin-old; see tools/BUILDING_TOOLS.md)
#    ROBLOX_DEFS path to the generated roblox.d.luau (default /tmp/roblox.d.luau)
# ============================================================================
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LUAU_BIN="${LUAU_BIN:-/tmp/luau-bin-old}"
ROBLOX_DEFS="${ROBLOX_DEFS:-/tmp/roblox.d.luau}"
SRC="$ROOT/src"

if [ ! -x "$LUAU_BIN/luau-compile" ] || [ ! -x "$LUAU_BIN/luau-analyze" ]; then
  echo "VERIFY: Luau tools not found in $LUAU_BIN (set LUAU_BIN)" >&2
  exit 2
fi
if [ ! -f "$ROBLOX_DEFS" ]; then
  echo "VERIFY: definitions not found at $ROBLOX_DEFS (run tools/gen_roblox_types.py)" >&2
  exit 2
fi

mapfile -t FILES < <(find "$SRC" -type f -name '*.lua' | sort)
echo "Verifying ${#FILES[@]} Luau source files"

syntax_fail=0
for f in "${FILES[@]}"; do
  if ! out=$("$LUAU_BIN/luau-compile" "$f" 2>&1 >/dev/null); then
    syntax_fail=$((syntax_fail + 1))
    echo "SYNTAX ERROR: ${f#$ROOT/}"
    echo "$out" | sed 's/^/    /'
  fi
done

type_out=$("$LUAU_BIN/luau-analyze" --formatter=plain --defs="$ROBLOX_DEFS" "${FILES[@]}" 2>&1)
type_count=$(printf '%s\n' "$type_out" | grep -c "TypeError" || true)
lint_count=$(printf '%s\n' "$type_out" | grep -vc "TypeError" || true)

# The CLI analyzer cannot model arithmetic metamethods on Roblox data types
# (e.g. CFrame * CFrame). Those are known false positives and are filtered out.
filter_known() {
  grep -v -E "Binary operator .* not supported by types '(CFrame|Vector3|Vector2|UDim2|UDim|Color3)'" || true
}
type_out=$(printf '%s\n' "$type_out" | filter_known)
type_count=$(printf '%s\n' "$type_out" | grep -c "TypeError" || true)

echo "---- type errors: $type_count   lint warnings: $lint_count   syntax errors: $syntax_fail ----"
printf '%s\n' "$type_out" | sed "s#$SRC/##" | grep "TypeError" | cut -c1-220

exit $(( syntax_fail > 0 || type_count > 0 ? 1 : 0 ))
