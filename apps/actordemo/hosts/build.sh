#!/bin/sh
# Builds /tmp/actordemo. Run from the repository root.
set -eu
rm -f /tmp/actordemo /tmp/libactordemo.a
blood build actordemo.main --emit staticlib -o /tmp/libactordemo.a
gcc -O2 apps/actordemo/hosts/demo.c pkg/cells/hosts/region.c /tmp/libactordemo.a -lpthread -lm -ldl -o /tmp/actordemo
