#!/bin/bash
# Clerks on NODES nodes ask accounts, another kind of actor, for their balance, TOKENS (1) at a time.   bash ask_cluster.sh [QUESTIONS] [NODES]
# HOW=1: accounts ask another before they answer. HOW=2: four accounts at once, all of them; 3: the first of them.
export POLL=${1:-20000}; L=$(mktemp -d); NODES=${2:-3}; PIDS=""; export ON=$NODES ACCOUNTS=10000
i=2; while [ $i -le $NODES ]; do ${DEMO:-/tmp/actordemo} node $i $((7700+i)) 1 7701 > $L/n$i 2>&1 & PIDS="$PIDS $!"; i=$((i+1)); done
${DEMO:-/tmp/actordemo} node 1 7701 0 0 $NODES 10000 10000 > $L/n1 2>&1 & PIDS="$PIDS $!"
k=0; while ! grep -q questions $L/n1 && [ $k -lt 90 ]; do sleep 1; k=$((k+1)); done; grep questions $L/n1; kill -9 $PIDS
