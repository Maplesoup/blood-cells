#!/bin/bash
# Messages hopping between random accounts on NODES nodes, TOKENS (1) at a time.   bash hop_cluster.sh [HOPS] [NODES]
# SPIN: how long guests stay awake, in nanoseconds. GRIND: first give account KEY this many steps of work.
# PIN=1 gives every node a core of its own.
L=$(mktemp); NODES=${2:-3}; PIDS=""; export ON=$NODES ACCOUNTS=10000
cpu() { cat /proc/$1/stat | awk '{print $14+$15}'; }
i=2; while [ $i -le $NODES ]; do ${PIN:+taskset -c $((i-1))} ${DEMO:-/tmp/actordemo} node $i $((7600+i)) 1 7601 >/dev/null 2>&1 & PIDS="$PIDS $!"; i=$((i+1)); done
${PIN:+taskset -c 0} ${DEMO:-/tmp/actordemo} node 1 7601 0 0 $NODES 10000 10000 0 0 ${1:-50000} > $L 2>&1 & PIDS="$PIDS $!"
k=0; while [ "$(grep -c hopping $L)" -lt 3 ] && [ $k -lt 90 ]; do sleep 1; k=$((k+1)); done; grep hopping $L
C=0; for p in $PIDS; do C=$((C+$(cpu $p))); done; echo "  processor time in all: $((C*10))ms"
kill -9 $PIDS; rm -f $L
