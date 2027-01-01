#!/bin/sh
# How fast NODES nodes on this machine get through PAY payments sent at one of them.
#   sh bench_cluster.sh [NODES] [PAY] [ACCOUNTS]
# KILL=1 kills the last node half a second after the first payments land, and counts what its death cost: its accounts, and what came for them after.
N="${DEMO:-/tmp/actordemo} node"; L=/tmp/actordemo_bench; mkdir -p $L; rm -f $L/*
NODES=${1:-3}; PAY=${2:-2000000}; ACC=${3:-10000}; PIDS=""; export ON=$NODES ACCOUNTS=$ACC
i=2; while [ $i -le $NODES ]; do $N $i $((7300+i)) 1 7301 > $L/n$i 2>&1 & PIDS="$PIDS $!"; i=$((i+1)); done
$N 1 7301 0 0 $NODES $PAY $ACC > $L/n1 2>&1 & PIDS="$PIDS $!"
if [ -n "$KILL" ]; then
  while ! grep -qE "paid [1-9]" $L/n1; do sleep 0.05; done; V=$(echo $PIDS | cut -d' ' -f$((NODES-1))); sleep 0.5; kill -9 $V; sleep 12; T=0
  i=1; while [ $i -lt $NODES ]; do V=$(sed -n 's/.*paid \([0-9]*\).*/\1/p' $L/n$i | tail -1); T=$((T+${V:-0})); i=$((i+1)); done
  echo "$NODES nodes, one killed: $((PAY-T)) of $PAY lost"; kill -9 $PIDS 2>/dev/null; exit
fi
S=0; T=0; k=0
while [ $T -lt $PAY ] && [ $k -lt 1200 ]; do
  sleep 0.1; k=$((k+1)); [ $S = 0 ] && grep -q sent $L/n1 && S=$(date +%s%N)
  T=0; for f in $L/n*; do V=$(sed -n 's/.*paid \([0-9]*\).*/\1/p' $f | tail -1); T=$((T+${V:-0})); done
done
echo "$NODES nodes: $T of $PAY paid, $(( ($(date +%s%N)-S)/1000000 ))ms after the last was sent; $(grep sent $L/n1 | sed 's/^ *//')"
kill -9 $PIDS 2>/dev/null
