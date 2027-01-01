#!/bin/sh
# A bank of actors on three nodes, which here are three folders on one machine, busy all the while. One order changes all of them, or
# none: a node that cannot take a release, or takes it and does badly, sees to that. The money must add up each time. It leaves its
# folder in /tmp, to look into. With a folder as its argument it uses the releases that are there.   sh apps/bank/check_nodes.sh [FOLDER]
set -eu; OLD=${1:-}; cd "$(dirname "$0")/../.."; R=$PWD; D=$(mktemp -d /tmp/nodes.XXXXXX); echo "in $D"; P1=""; P2=""; P3=""
trap 'kill -9 $P1 $P2 $P3 2>/dev/null || true' EXIT
blood build graftctl.main --release --export-rt -o "$D/graft" > "$D/log" 2>&1 || { cat "$D/log"; exit 1; }
cd "$D"; A="$D/graft"
bad() { echo "FAILED: $1"; [ -f "$D/said" ] && cat "$D/said"; for i in 1 2 3; do echo "node $i:"; tail -5 "$D/n$i/run.log"; done; exit 1; }
expect() { grep -q "$1" "$D/said" || bad "expected: $1"; }
at() { n=$1; shift; (cd "$D/n$n" && timeout 200 "$A" "$@" > "$D/said" 2>&1); }
refuse() { if at "$@"; then bad "$* should not work"; fi; }
runs() { at 1 status || bad status; k=$(grep -c "release $1 in charge" said || true); [ "$k" = "${2:-3}" ] || bad "$k nodes run release $1"; }

if [ -n "$OLD" ]; then cp -r "$OLD/releases" "$OLD/graft.pub" "$OLD/.graft" .; [ -f .graft/group ] || $A group > said; else
  mkdir -p std pkg bank; cp -r "$R/std/." std/; cp -r "$R/pkg/graft" "$R/pkg/cells" pkg/
  echo 'Workspace { members: ["std", "pkg/*", "bank"] }' > workspace.blood
  echo 'Package { name: "bank", deps: [Dep { name: "graft" }, Dep { name: "cells", allow_ffi: true }] }' > bank/package.blood
  $A key > said; $A group > said
  three="s/ON: u64 = 1u64/ON: u64 = 3u64/; s/LEFT: u64 = 1_999u64/LEFT: u64 = 666u64/"; sed "$three" "$R/apps/bank/bank.txt" > bank.txt
  sed -f "$R/apps/bank/first.sed" bank.txt > bank/main.blood; $A build bank > said 2>&1 || bad "release 1"; cp -r bank/history h1
  make() { # NAME, an edit of the program, an edit of the steps
    rm -r bank/history; cp -r h1 bank/history; sed -e "$2" bank.txt > bank/main.blood
    if $A build bank > said 2>&1; then bad "$1 has a step to write"; fi; expect fill_in
    sed -i -e 's/currency: fill_in()/currency: "GBP"/' -e 's/payments: fill_in()/payments: 0/' -e 's/post: fill_in()/post: "unknown"/' -e "$3" bank/history/change.blood
    $A build bank > said 2>&1 || bad "$1"; mv releases/bank-2.so "releases/$1.so"; mv releases/bank-2.so.sig "releases/$1.so.sig"; }
  make good '' ''
  # Crashes beside its actors where there is a file `poison`.
  make moody 's/^    while !cells.pool_over(p) {/&\n        if std.sys.Fs.exists("poison") ?? false { let none: Vec<u64> = []; let _ = none[ME] }/' ''
  make up '' 's/^pub fn acc_up(.*{$/&\n    let none: Vec<u64> = []\n    let _ = if s.ref == "account number 77" { none[0] } else { 0 }/'
fi
for i in 1 2 3; do mkdir -p n$i/.graft; cp graft.pub n$i/; cp .graft/group n$i/.graft/; done
node() { i=$1; shift; cd "$D/n$i"; "$A" run "$@" --at 127.0.0.1 > run.log 2>&1 & P=$!; cd "$D"; sleep 1.5; }
begin() { echo "$1"; kill -9 $P1 $P2 $P3 2>/dev/null || true; sleep 0.3; for i in 1 2 3; do rm -f n$i/.graft/nodes n$i/.graft/last n$i/count n$i/counted n$i/poison; done
  node 1 "$D/releases/bank-1.so" --port 8100; P1=$P; node 2 --port 8200 --join 127.0.0.1:8100; P2=$P; node 3 --port 8300 --join 127.0.0.1:8200; P3=$P; up 3; }
up() { t=0; while at 1 status; [ "$(grep "in charge" said | grep -vc " 0 of 64 groups")" != "$1" ]; do sleep 0.2; t=$((t+1)); [ $t -lt 100 ] || bad "$1 nodes should be up"; done; }
total() { # what release $1 has counted, asked on node $3
  q=0; t=0; while [ $q -lt 4 ] && [ $t -lt 400 ]; do t=$((t+1)); at 1 status || true; if grep "in charge" said | grep -qv " 0 questions"; then q=0; else q=$((q+1)); fi; sleep 0.2; done
  printf %s "$1" > "n${3:-1}/count"; t=0; while [ ! -f "n${3:-1}/counted" ] && [ $t -lt 200 ]; do sleep 0.2; t=$((t+1)); done; cp "n${3:-1}/counted" said; expect "$2"; }
WHOLE="paid 400200 answered 400200 silent 0 homes 15000"

begin "nodes join, get the release that runs, and each has actors of its own"; runs 1; [ -f n3/releases/bank-1.so ] || bad "node 3 has the library"
[ "$(grep "in charge" said | grep -vc " 0 of 64 groups")" = 3 ] || bad "each has actors"
mkdir -p n4/.graft; cp graft.pub n4/; echo wrong > n4/.graft/group; if (cd n4; timeout 60 "$A" run --at 127.0.0.1 --port 8400 --join 127.0.0.1:8100) > said 2>&1; then bad "another secret"; fi; expect "has another"
at 1 check "$D/releases/good.so" || bad check; runs 1
echo "one order, and all have it"; at 1 upgrade "$D/releases/good.so" --trial 1 || bad upgrade; expect "node 3: release 2 has taken over"; expect "all 3 nodes run release 2"; runs 2; total 2 "$WHOLE" 3
begin "one order, and all are back"; at 2 upgrade "$D/releases/good.so" --trial 0 || bad upgrade; runs 2; at 3 rollback || bad rollback; runs 1; total 1 "$WHOLE" 2
begin "a step that fails for one actor anywhere: taken back"; refuse 1 upgrade "$D/releases/up.so" --trial 1; expect "taken back: its steps"; runs 1; total 1 "$WHOLE"
begin "one node does badly, and all go back"; touch n3/poison; refuse 1 upgrade "$D/releases/moody.so" --trial 1; expect "node 3: release 2 was taken back: what runs beside"; expect "all nodes are back"; rm -f n3/poison; runs 1; total 1 "$WHOLE"
begin "one that did well does badly later, and all go back"; (at 1 upgrade "$D/releases/moody.so" --trial 4 && touch through || true) & U=$!; t=0
while ! (cd n1; "$A" status 2>/dev/null) | grep -q "release 2 on trial" || ! (cd n1; "$A" status) | grep -q "release 2 in charge"; do sleep 0.2; t=$((t+1)); [ $t -lt 200 ] || break; done
touch n1/poison; wait $U; rm -f n1/poison; [ ! -f through ] || bad "it should not get through"; expect "node 1: what runs beside"; expect "all nodes are back"; runs 1; total 1 "$WHOLE"
begin "one node is away, and nothing changes"; kill -9 $P2; refuse 1 upgrade "$D/releases/good.so"; expect "nothing has been changed"; expect "node 2: .*does not answer"; runs 1 2
at 1 forget 2 || bad forget; at 1 upgrade "$D/releases/good.so" --trial 0 || bad upgrade; expect "all 2 nodes run release 2"
echo "it comes back, and gets what the others run"; node 2 --port 8200; P2=$P; up 3; runs 2
begin "whoever carries it out dies"; (at 1 upgrade "$D/releases/good.so" --trial 6 || true) & t=0
while ! (cd n3; "$A" status 2>/dev/null) | grep -q "release 2 on trial" || ! (cd n3; "$A" status) | grep -q "release 2 in charge"; do sleep 0.2; t=$((t+1)); [ $t -lt 200 ] || break; done
kill -9 $P1; sleep 20; at 3 status || true; expect "does not answer"; [ "$(grep -c "release 1 in charge" said)" = 2 ] || bad "both others should run release 1"
(cd n1; exec "$A" run > run.log 2>&1) & P1=$!; sleep 1.5; up 3; runs 1; at 3 upgrade "$D/releases/good.so" --trial 0 || bad upgrade; runs 2
echo "release, on nodes: ok"
