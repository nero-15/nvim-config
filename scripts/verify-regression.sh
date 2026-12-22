#!/bin/bash
# R-06/R-21: silent failure・計測欠落を green にしない。実 nvim は起動しない。
set -euo pipefail
SOURCE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# 実作業木を書き換えない: 今の内容（未コミットを含む）の写しを一時リポジトリにして、そこで検証スクリプトを回す。
# 実作業木に probe を置くと、同時に走る本物の検証の tree ID を変えてしまう。
WORK=$(mktemp -d "${TMPDIR:-/tmp}/verify-regression.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
mkdir "$WORK/repo"
(cd "$SOURCE" && git ls-files -coz --exclude-standard -- ':!.claude/worktrees' \
  | while IFS= read -r -d '' f; do [ -e "$f" ] && printf '%s\0' "$f"; done | tar --null -T - -cf -) | tar -xf - -C "$WORK/repo"
ROOT="$(cd "$WORK/repo" && pwd)"
git -C "$ROOT" init -q
git -C "$ROOT" add -A
git -C "$ROOT" -c user.name=verify -c user.email=verify@example.invalid commit -qm fixture
export VERIFY_FIXTURE_ROOT="$ROOT"
nvim() {
  [ "$(readlink "$XDG_CONFIG_HOME/nvim")" = "$VERIFY_FIXTURE_ROOT" ] || return 99
  case "$*" in
    *smoke.lua*) [ "$VERIFY_FIXTURE_MODE" != smoke-failure ]; return ;;
    *--clean*|*-c*) return 0 ;;
  esac
  [ "$VERIFY_FIXTURE_MODE" != silent-failure ] || return 42
  while [ "$#" -gt 0 ]; do
    if [ "$1" = --startuptime ]; then
      shift
      if [ "$VERIFY_FIXTURE_MODE" != missing-timing ]; then
        echo '020.000  001.000: --- NVIM STARTED ---' >> "$1"
      fi
      break
    fi
    shift
  done
  return 0
}
export -f nvim
# 本テストはshellの成否判定だけが対象。graphテストは外側のV-10で実行する。
node() { case "$VERIFY_FIXTURE_MODE $*" in "graph1-failure "*shard=1/*|"graph2-failure "*shard=2/*) return 7 ;; esac; return 0; }
export -f node
# 1 つの条件で検証スクリプトを回し、出力・終了コード・検証済みの記録を別々に残す (R-15)。
run_mode() {
  result=0
  VERIFY_FIXTURE_MODE=$1 NVIM_VERIFY_STAMP_FILE="$WORK/$1.stamp" bash "$ROOT/scripts/verify.sh" > "$WORK/$1.out" 2>&1 || result=$?
  echo "$result" > "$WORK/$1.code"
}
die() { echo "$1"; cat "$WORK/$2.out"; exit 1; }
# 裏で回す検査 (V-7・V-10) は、どれか一つの赤でも全体の赤になること。
for mode in silent-failure missing-timing smoke-failure graph1-failure graph2-failure valid; do run_mode "$mode" & done
wait
for mode in silent-failure missing-timing smoke-failure graph1-failure graph2-failure; do
  [ "$(cat "$WORK/$mode.code")" -ne 0 ] || die "false green: $mode" "$mode"
  [ ! -e "$WORK/$mode.stamp" ] || die "red recorded a verified tree: $mode" "$mode"
done
[ "$(cat "$WORK/valid.code")" -eq 0 ] || die "valid run was not green" valid
grep -q '^tree=[0-9a-f]\{40,\}$' "$WORK/valid.stamp" || die "green did not record the verified tree" valid
# 検証中に内容が変わったら、exit 0 でも検証済みの記録を残さない（ほかの条件が終わってから、最後に書き換える）。
nvim() { : > "$VERIFY_FIXTURE_ROOT/.verify-regression-probe"; case "$*" in *--startuptime*) ;; *) return 0 ;; esac
  while [ "$#" -gt 0 ]; do if [ "$1" = --startuptime ]; then echo '020.000  001.000: --- NVIM STARTED ---' >> "$2"; break; fi; shift; done; return 0; }
export -f nvim
run_mode changed
[ "$(cat "$WORK/changed.code")" -eq 0 ] || die "content change alone must not be red" changed
[ ! -e "$WORK/changed.stamp" ] || die "content changed during verify but a verified tree was recorded" changed
grep -q "検証中に作業木が変わりました" "$WORK/changed.out" || die "content change during verify was not reported" changed
echo 'verify harness: silent failure / missing timing / background failure / checkout isolation / stamp conditions passed'
