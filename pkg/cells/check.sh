#!/bin/sh
# Every test of the library in one go, so that it is compiled once.   sh pkg/cells/check.sh [SEEDS]
# With SEEDS (say 100) those that take a seed also run with that many.
cd "$(dirname "$0")/../.." || exit 1
export BLOOD_JOBS="${BLOOD_JOBS:-$(getconf _NPROCESSORS_ONLN)}"
blood test pkg/cells || exit 1
[ -z "$1" ] || blood test pkg/cells --seeds "0:$1"
