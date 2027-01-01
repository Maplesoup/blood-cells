# actorlab: comparisons with Elixir and Pony

What the figures at the end of `pkg/cells/README.md` were measured against. The first engine and its experiments, from which
`pkg/cells` grew, are in the history of this folder.

    elixir apps/actorlab/beam/bench.exs

Pony (`pony/`): compile `hosts/natives.c` and `pony/rss.c` into `/tmp/ponylib/libactorlab_natives.a`, then
`ponyc -o /tmp -b ponybench pony` and `/tmp/ponybench WORKLOAD ARGS`: `idle N`, `token|hop|hop8 ACTORS HOPS
IN_FLIGHT`, `data ACTORS HOPS BYTES`, `hog COUNT`, `crunch`. Probes are stamped with when they were due.

Number crunching and C calls (`crunch.blood`, `hosts/crunch.c`, `beam/crunch.exs`):

    blood build actorlab --emit staticlib -o /tmp/libcrunch.a
    gcc -O2 apps/actorlab/hosts/crunch.c apps/actorlab/hosts/natives.c /tmp/libcrunch.a -lpthread -lm -ldl -o /tmp/crunchbench

For BEAM, build `crunch_nif.c` with `natives.c` as a shared library and pass its path,
without `.so`, as `NIF`.
