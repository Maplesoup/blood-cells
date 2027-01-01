#!/bin/sh
# Three nodes have a part of 9,000 accounts each, and the payments must add up. Then one is killed: its accounts are gone, and those of the others go on.
N="/tmp/actordemo node"; L=/tmp/actordemo_logs; mkdir -p $L; rm -f $L/*; PAY=${1:-198000}; export ON=3 ACCOUNTS=9000
total() { echo "$1:"; T=0; for i in $2; do S=$(grep "holds" $L/n$i | tail -1 | cut -d' ' -f2-); echo "  $S"; T=$((T + $(echo "$S" | sed 's/.*paid \([0-9]*\).*/\1/'))); done; echo "  paid in all: $T of $3"; }
$N 1 7201 0 0 > $L/n1 2>&1 & P1=$!; sleep 1
$N 3 7203 1 7201 > $L/n3 2>&1 & P3=$!; sleep 1
$N 2 7202 1 7201 3 $PAY 9000 > $L/n2 2>&1 & P2=$!; sleep 7
grep sent $L/n2; total "three nodes" "1 2 3" $PAY
kill -9 $P3; sleep 6
$N 4 7204 1 7201 3 $PAY 9000 > $L/n4 2>&1 & P4=$!; sleep 8
total "n3 was killed, and another pays as much again" "1 2" $((PAY * 4 / 3))
kill -9 $P1 $P2 $P4
