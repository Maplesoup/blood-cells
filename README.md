# cells

**Small independent units that do one job each and talk by sending messages.** They are known as actors, and are what Elixir and Erlang are built on, here for Blood.

## What it is for

A busy program has many things going on at once: a thousand chat rooms, orders, players or devices. If they all share memory, they have to take turns, and one that crashes can take the rest along.
With actors each of them keeps its own state, which nobody else can touch, and deals with one message after another. So there are no locks to get wrong.

- **It survives crashes.** An actor that crashes starts again at once, and the others do not notice.
- **It is not bound to one machine.** Sending to an actor looks the same wherever it is.
- **It can be changed while it runs**, with [graft](https://github.com/Maplesoup/blood-graft).
- **Mistakes show when it is compiled.** A message that an actor does not understand is an error, and not a surprise later on.

Use it for things that live for a while, change, and are many. For a sum to work out or a file to read you need no actor: a plain function or a job will do.

| You also want to | Take |
|---|---|
| find an actor by its name on any machine | [marrow](https://github.com/Maplesoup/blood-marrow) |
| keep something when a machine is lost | [helix](https://github.com/Maplesoup/blood-helix) |
| put out a new version while it runs | [graft](https://github.com/Maplesoup/blood-graft) |

It needs a Blood with a few additions: see [getting started](#getting-started). A prototype, for Linux on x86-64.

## Getting started

It needs a Blood with a few additions, which is in [Maplesoup/blood](https://github.com/Maplesoup/blood/tree/actors-proto), on the branch `actors-proto`. To build that takes about ten minutes, and 16 GB of memory with some swap, on Linux with
Clang 23: the steps are in [the workflow that does it](https://github.com/Maplesoup/blood/blob/actors-proto/.github/workflows/proto-compiler.yml). Put the `blood` that comes out of it in your path.

```sh
git clone https://github.com/Maplesoup/blood-cells && cd blood-cells
sh setup.sh                    # fetches what it is built with into this folder
blood test pkg/cells
```

These try it for real, as whole programs:

```sh
sh apps/bank/check_actors.sh
sh apps/bank/check_nodes.sh
sh pkg/cells/check.sh
```

Your own program goes into a folder under `apps`. It is listed in `workspace.blood`, and has `Dep { name: "cells", .. }` in its `package.blood`.

## What it looks like

An actor is a service whose functions take its state first. There are no messages to declare: the compiler makes them from the functions.

```blood
@derive(bind.Pack) pub struct Account { paid: u64 }

@derive(cells.Actor)
pub service Bank {
    fn start(_me: cells.Id<Account>) -> Account { Account { paid: 0 } }

    // Told something: returns nothing.
    fn pay(mut s: Account, amount: u64) { s.paid += amount }

    // Asked something: what it returns is the answer.
    fn balance(s: Account) -> u64 { s.paid }
}
```

Another actor starts one with `ctx.start(Bank.msg_start())`, tells it something with `ctx.send(to, Bank.msg_pay(5))`, and asks it with `ctx.ask(..)`.

**To write code with it, go on to the [guide](GUIDE.md)**: everything that an actor can do, how to test it, how several machines work together, and what to do about what must not be lost.

## Good to know

- **An actor's memory is gone when it crashes**, or when its machine does. Save what matters, for example in [helix](https://github.com/Maplesoup/blood-helix).
- A message is handled at most once, and may be lost with a machine. Who needs to be sure asks, and waits for the answer.
- What machines say to each other is not encrypted. Keep them in a network of their own.
- Something that takes long, such as calling a web service, is handed over as a job, so that the actor can go on with its messages. About 250 jobs can be under way in a program at a time.

## Against Elixir 1.20.5 on OTP 29 and Pony 0.78.2

Two cores, all nodes on one machine, medians, December 2026. `apps/actordemo/beam` and `apps/actorlab` have the programs.

| | Blood | Elixir | Pony |
|---|---|---|---|
| a message to a random actor, 100 in flight | 0.23us | 1.15us | 0.53us |
| the same, 1,000 in flight | 0.24us | 0.68us | 0.20us |
| 2M payments over three nodes | 2.4s | 2.8s | |
| one message at a time over three nodes, a hop | 17us | 15us | |
| one question and answer at a time over three nodes | 33us | | |

Pony has no nodes.
