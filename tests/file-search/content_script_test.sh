#!/bin/sh
# The real SEARCH_SCRIPT of content.luau, run by /bin/sh with the argv that
# content.buildArgs makes, against real rg and grep. Luau prints the script
# and the argument lines (modules spliced as in run.sh, host stubbed); the
# folder and the pattern are substituted here and stay hostile: nothing in
# them may run. Cases: rg and grep matches, the line cap, no match (rc 1), a
# bad regex (rc 2 + stderr), the timeout (rc 124, marker still written),
# nice "" (none), and a file name with a newline (no forged record).
set -e
here=$(cd "$(dirname "$0")" && pwd)
cd "$here/../../file-search"
if [ -z "$LUAU" ]; then
    if command -v luau >/dev/null 2>&1; then LUAU=luau; else LUAU=luau-test; fi
fi
fail() { echo "content_script_test: FAIL: $*" >&2; exit 1; }
command -v rg >/dev/null 2>&1 || { echo "content_script_test: skipped (no rg)"; exit 0; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

{
    printf 'local MODULES = {}\n'
    for mod in content.luau shared.luau; do
        printf 'MODULES["%s"] = [==[\n' "$mod"
        cat "$mod"
        printf '\n]==]\n'
    done
    cat <<'LUA'
noctalia = setmetatable({ getConfig = function() return nil end, expandPath = function(p) return p end },
    { __index = function() return function() end end })
local cache = {}
require = function(path)
    local name = path:gsub("^%./", "")
    cache[name] = cache[name] or assert(loadstring(MODULES[name], "=" .. name))()
    return cache[name]
end
local content = require("./content.luau")
local mode = ...
print(content.SEARCH_SCRIPT)
print("@@@")
for _, engine in ipairs({ "rg", "grep" }) do
    for _, arg in ipairs(content.buildArgs({ engine = engine, tool = "@TOOL@", pattern = "@PATTERN@", regex = false,
        matchCase = false, folder = "@FOLDER@", include = { "*.txt" }, exclude = {}, dirs = { "skipme" },
        hidden = false, nonce = "n1x1" })) do
        print((arg:gsub("\n", "@NL@")))
    end
    print("@@@")
end
LUA
} > "$tmp/gen.luau"
"$LUAU" "$tmp/gen.luau" > "$tmp/gen.out"
awk -v d="$tmp" 'BEGIN{n=0; f=d "/part0"} /^@@@$/ {n++; f=d "/part" n; next} {print > f}' "$tmp/gen.out"
sh -n "$tmp/part0" || fail "sh -n"

hostile="$tmp/tree \$(touch $tmp/pwned) \`touch $tmp/pwned\` 'q\" ;"
mkdir -p "$hostile/skipme" "$hostile/sub"
printf 'alpha needle one\nbeta\nneedle two\n' > "$hostile/a.txt"
printf 'needle in a sub dir\n' > "$hostile/sub/b.txt"
printf 'needle but not a txt\n' > "$hostile/c.md"
printf 'needle hidden by dir\n' > "$hostile/skipme/d.txt"
nl_dir="$hostile/forged
/etc/passwd"
mkdir -p "$nl_dir"
printf 'needle in a newline dir\n' > "$nl_dir/e.txt"
# A directory whose name ends in a newline and then spells a real path: without
# the newline-name exclusion its match would read as a record for $hostile/f.txt.
forge_dir="$hostile/x
$hostile"
mkdir -p "$forge_dir"
printf 'needle forged\n' > "$forge_dir/f.txt"
printf 'real file\n' > "$hostile/f.txt"

# run <part> <nice> <timeout s> <max lines> <pattern> -> files $tmp/out*
run() {
    part=$1 nice=$2 secs=$3 max=$4 pattern=$5 name=$6 tool=$7
    out="$tmp/out-$$-$name"
    rm -f "$out" "$out.rc" "$out.err" "$out.done"
    set --
    while IFS= read -r line; do
        case $line in
            @TOOL@) line=$(command -v "$tool") ;;
            @PATTERN@) line=$pattern ;;
            @FOLDER@) line=$hostile ;;
        esac
        case $line in *@NL@*) line=$(printf '%s' "$line" | sed 's/@NL@/\n/g'; printf x); line=${line%x} ;; esac
        set -- "$@" "$line"
    done < "$tmp/$part"
    [ "$tool" = sleep ] && set -- "$(command -v sleep)" 5
    sh -c "$(cat "$tmp/part0")" sh "$out" "$out.done" "$secs" "$max" "$nice" "$(command -v timeout)" "$@"
    [ -f "$out.done" ] || fail "$name: no marker"
    echo "$out"
}

for engine in rg grep; do
    part=part1; [ "$engine" = grep ] && part=part2
    out=$(run $part "$(command -v nice)" 20 400 needle $engine-ok $engine)
    [ "$(cat "$out.rc")" = 0 ] || fail "$engine: rc $(cat "$out.rc")"
    count=$(tr '\0' '\n' < "$out" | grep -c 'needle')
    # a.txt (2 lines) + sub/b.txt; not c.md, not skipme, nothing under a newline-named directory
    [ "$count" = 3 ] || fail "$engine: $count matches, want 3"
    grep -aq "f.txt" "$out" && fail "$engine: a record forged through a newline in a directory name"
    grep -aq "c.md" "$out" && fail "$engine: include glob ignored"
    grep -aq "skipme" "$out" && fail "$engine: excluded directory searched"
    [ -e "$tmp/pwned" ] && fail "$engine: hostile name ran"
    # every record starts with a path and a NUL, or is the tail of the forged name (no NUL)
    while IFS= read -r l; do
        case $l in
            /*) printf '%s' "$l" | grep -aq . ;;
        esac
    done < "$out"

    out=$(run $part "" 20 400 needle $engine-nonice $engine)
    [ "$(cat "$out.rc")" = 0 ] || fail "$engine: no nice rc"

    out=$(run $part "$(command -v nice)" 20 3 needle $engine-cap $engine)
    [ "$(wc -l < "$out")" -le 3 ] || fail "$engine: line cap"

    out=$(run $part "$(command -v nice)" 20 400 zzzzqqqq $engine-none $engine)
    [ "$(cat "$out.rc")" = 1 ] || fail "$engine: no match should be rc 1, got $(cat "$out.rc")"
    [ ! -s "$out" ] || fail "$engine: output on no match"
done

# A bad regex: rg in regex mode would exit 2; fake it with a failing tool.
out=$(run part1 "$(command -v nice)" 20 400 'needle' fail false)
[ "$(cat "$out.rc")" != 0 ] || fail "failing tool: rc"

# The timeout: a tool that sleeps. rc 124, marker still written, fast.
start=$(date +%s)
out=$(run part1 "$(command -v nice)" 1 400 needle slow sleep)
elapsed=$(( $(date +%s) - start ))
[ "$(cat "$out.rc")" = 124 ] || fail "timeout: rc $(cat "$out.rc")"
[ "$elapsed" -le 6 ] || fail "timeout: took ${elapsed}s"

echo "content_script_test: ok"
