#!/bin/bash
# Clerks on NODES nodes ask accounts, another kind of actor, for their balance, TOKENS (1) at a time.   bash ask_cluster.sh [QUESTIONS] [NODES]
# HOW=1: accounts ask another before they answer. HOW=2: four accounts at once, all of them; 3: the first of them.
# Every answer has its clerk pay that account 1, so the total must come to 10000 + QUESTIONS.
export POLL=${1:-20000}; L=$(mktemp -d); NODES=${2:-3}; PIDS=""; export ON=$NODES ACCOUNTS=10000
i=2; while [ $i -le $NODES ]; do ${DEMO:-/tmp/actordemo} node $i $((7700+i)) 1 7701 > $L/n$i 2>&1 & PIDS="$PIDS $!"; i=$((i+1)); done
${DEMO:-/tmp/actordemo} node 1 7701 0 0 $NODES 10000 10000 > $L/n1 2>&1 & PIDS="$PIDS $!"
k=0; while ! grep -q questions $L/n1 && [ $k -lt 90 ]; do sleep 1; k=$((k+1)); done; sleep 1; grep questions $L/n1
T=0; for f in $L/n*; do V=$(sed -n 's/.*paid \([0-9]*\).*/\1/p' $f | tail -1); T=$((T+${V:-0})); done
echo "  answered: $((T-10000)) of $POLL"; kill -9 $PIDS
