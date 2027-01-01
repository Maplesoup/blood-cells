# Writing actors with cells

For whoever writes code with it, person or language model. What it is for is in the [README](README.md).

An actor is a service whose functions take its state first. There are no messages to declare:

    @derive(bind.Pack) pub struct Account { paid: u64, seen: u64 }

    @derive(cells.Actor)
    pub service Bank {
        fn start(_me: cells.Id<Account>) -> Account { Account { paid: 0, seen: 0 } }

        // Told: returns nothing.
        fn pay(mut s: Account, amount: u64) { s.paid += amount }

        // Asked: what it returns is the answer.
        fn balance(s: Account) -> u64 { s.paid }

        // Sends: takes `ctx`. Here it asks another account, and says what to do with the answer.
        fn check(_s: Account, other: cells.Id<Account>, mut ctx: cells.Context<Account>) {
            ctx.ask(other, Bank.msg_balance(), std.time.millis(500), Bank.then_checked(other))
        }

        // Gets an answer: takes `cells.Reply`, and then whatever was given to `then_checked`.
        fn checked(mut s: Account, reply: cells.Reply<u64>, _other: cells.Id<Account>) {
            match reply { .Got(n) => s.seen = n, .TooLate => (), .Down => () }
        }
    }

The derive makes, for a service `Bank` with functions `x`:

| | is |
|---|---|
| `Bank.msg_start(..)` | what to start one with: what `start` takes after `me` |
| `Bank.at(machine, 7)` | the actor of this kind that was started as number 7 on that machine, an `cells.Id<Account>` |
| `Bank.msg_x(..)` | what to tell or ask it, where `x` returns nothing or something |
| `Bank.then_x(..)` | what to do with an answer, where `x` takes a `Reply` |

And these are used with

| in an actor, with `mut ctx: cells.Context<Account>` | outside actors |
|---|---|
| `ctx.start(Bank.msg_start())`, which answers its id and looks after it | `cells.pool_start(pool, Bank.msg_start())` |
| `ctx.stop(who)`, `ctx.watch(who, Bank.msg_gone(..))`, see below | |
| `ctx.send(to, Bank.msg_pay(5))` | `cells.pool_send(pool, to, Bank.msg_pay(5))` |
| `ctx.ask(to, Bank.msg_balance(), within, then)` | `cells.pool_ask(pool, to, Bank.msg_balance(), within)`, which waits and returns the `Reply` |
| `ctx.after(delay, Bank.msg_pay(5))`, to itself | |
| `ctx.run(job, within, then)`, see below | |
| `ctx.ask_all(..)`, `ctx.ask_some(..)`, `ctx.ask_first(..)`: many at once, see below | |

`ctx.send` takes only a function that returns nothing. To have something done and not wait for its answer, write one that returns nothing, and let both share a helper.

`ctx.me` is the actor itself, and `ctx.me.number` its number, a `u64`. A function that wants no more than that takes `ctx` without `mut`. What is given as `then`
stays with the actor that asks: the other is only told where to send its answer.

- The state, and every type that is sent, derives `bind.Pack`. `Option`, `Vec` and `Map` of such types will do.
- The `S` of `cells.Id<S>` and `cells.Context<S>` is the state of the actor that is meant. Every kind of actor has a state
  type of its own, named differently from its service, so that the compiler knows who understands what. A struct that holds an id is cloned, not `Copy`.
- **An actor is there once somebody has started it**, and on one machine for good: see below. Ids can be compared: `a == b`, `a < b`. An actor may send to and ask itself.
- `msg_x`, `job_x` and `then_x` take every `str` and `Vec<u8>` by `move`, also where `x` only reads it: `Bank.msg_label(name.clone())`, or `name` taken by `move`.
- `ctx` comes last: `fn told(mut s: Account, reply: cells.Reply<u64>, who: u64, mut ctx: ..)`. It is not among the arguments of `msg_x` and `then_x`, nor is the `Reply`: a function can start to send
  without its callers noticing, and one that takes nothing else is `Bank.then_done()`. Every function of the service is a
  message, and one that answers may take `ctx`, too; a helper stands outside of it. `start` may take it after `me`, to set a timer, ask for something or start children
  before the actor hears anything else. A `Vec` or `str` that a function keeps, it takes by `move`: `move parts: Vec<u64>`.
- Defaults on the fields keep `start` short: with `struct Account { paid: u64 = 0, seen: Map<u64, u64> = Map.new() }` it is
  `Account {}`.
- What a function sends leaves in the order it was written, when the function has finished, and not at all if it
  crashes. It cannot wait for an answer: the actor goes on with other things, and the answer comes to the function named with `then_`. What that needs to know,
  pass to `then_x(..)`; what others may change meanwhile, look up in the state again. For several things under way at
  once, keep a `Map` in the state and pass its key to `then_x(..)`.
- Every question ends once: `Got` the answer, `TooLate`, or `Down` when the other crashed on it or is not there. After
  `TooLate` it may still be carried out, and its answer is dropped. If the machine of the other dies first, it ends `Down` as soon as that is known.
- One function handles the answers to a question, wherever it is asked. Give it what differs, and `match` on both; a case
  left out does not compile. Two functions for the same question soon differ by accident:

      fn charged(mut s: Sale, reply: cells.Reply<bool>, coupon: Option<u64>) {
          match (reply, coupon) {
              (.Got(true), _) => s.paid = true
              (.Got(false), .None) => s.failed = true
              (.Got(false), .Some(c)) => { s.failed = true; s.unused.push(c) }
              (.TooLate | .Down, _) => s.unsure = true
          }
      }

- **An actor's memory is lost when it crashes.** It starts again at once, on the same machine, with the same id and from what it was started with: `start` is called again. Whoever asked hears `Down`, and
  nobody else is told. Its timers are gone and its children are stopped, as `start` sets and starts new ones. What it had sent still arrives, and answers to what it asked still come: `then_x(..)` brings
  along what it was given. What must not be lost is saved: see [What must not be lost](#what-must-not-be-lost).
- Arithmetic that overflows, an unsigned number that would fall below 0 and an index that is out of range all crash the actor, and end a
  test or any program that is not built as a library. So compare before you subtract: `if s.money < amount { return false }`.
- Whatever a function changed before it says no stays changed. So look at everything first, or change a copy: with a loop that takes one thing
  after the other, `let rest = s.stock.clone()`, take from `rest`, and `s.stock = rest` at the end.
- What one actor sends another on the same node always arrives, unless one of them crashes on the way, and in the order it was sent.
- Every function of the service is a message, so steps that two of them share go in a helper outside of it, `fn tidy(mut s: Account)`, or,
  if they ask something, in a function that both send to themselves: `ctx.send(ctx.me, Bank.msg_go(..))`.
- Times are made of an `i64`: `std.time.seconds(5)`, or `std.time.seconds(n.to_i64())` for a `u64`.
- In Blood `let` can be changed (there is no `let mut`), and a call that changes an argument says so: `tidy(mut s)`.
- `child_fell(mut s, child: cells.AnyId)` and `family() -> cells.Family` are for an actor with children, below.

Every actor is started, and never by a message to it:

- `ctx.start(Wallet.msg_start(100))` starts a new one and answers its id. No two in the whole cluster ever get the same. It belongs to the actor that started it, and goes when that does: see [Children](#children).
- One that others have to find has a name: `marrow.start(..)` of [marrow](https://github.com/Maplesoup/blood-marrow) finds it on any machine or starts it, and starts it again elsewhere if its machine dies.

So: **if others have to find it, or it is to outlive whoever starts it, `marrow`. If not, `ctx.start`.**

      fn start(_me: cells.Id<Purse>, money: u64) -> Purse { Purse { money } }      // in the service `Wallet`

      fn open(mut s: Sale, mut ctx: cells.Context<Sale>) {
          let wallet = ctx.start(Wallet.msg_start(100))
          s.wallet = .Some(wallet)                                                  // an `Option<cells.Id<Purse>>`
          ctx.ask(wallet, Wallet.msg_charge(5), std.time.seconds(1), Order.then_charged())
      }

The id can be used and passed on at once: nothing reaches the actor before its `start`. If the function that starts it crashes, it never was.

**It lives on the machine where it was started**, which its id says: `id.machine()`, a number from 1. For the actor at work that is `ctx.me.machine()`, and for a pool
`cells.machine(pool)`. A program by itself is machine 1. It never moves, so if its machine is gone, so is the actor. `ctx.machines()` and `cells.machines(pool)` tell which there are.

It is there until it is stopped: `ctx.stop(ctx.me)` once it has done what it was there for, or `ctx.stop(other)`. It finishes the message that it is at, and what that sends goes out. Then it is gone with
its children, and nobody starts it again.

Whoever asks one that is not there hears `Down`, as when it crashed: it was stopped, or its machine is gone. What is sent to it is dropped. To hear of it without asking, watch it:

    ctx.watch(wallet, Order.msg_wallet_gone(7))      // told once, when the wallet is no more, or at once if it is not there now

A crash is no end: whoever watches hears nothing of it.

What every machine has one of, such as what looks after its disk, is started where the program begins, as number 1 of its kind: `cells.pool_start_as(pool, 1, Keeper.msg_start())`. Whoever needs that of
its own machine writes `Keeper.at(ctx.me.machine(), 1)`. This is for what belongs to a machine, and a library mostly brings it along. Anything else has a name.

Ids are kept in the state as they are, never as plain numbers, which would lose what kind of actor is meant. A room
that remembers who is inside:

    @derive(bind.Pack) pub struct Members { inside: Vec<cells.Id<Ear>>, line: Vec<cells.Id<Ear>>, scores: Map<cells.Id<Ear>, u64> }

    fn join(mut s: Members, who: cells.Id<Ear>) { if !s.inside.contains(who) { s.inside.push(who) } }
    fn leave(mut s: Members, who: cells.Id<Ear>) { s.inside.retain { x => x != who } }     // takes out of a list
    fn next(mut s: Members) {
        if s.line.len() == 0 { return }
        let first = s.line[0]
        s.line = s.line.slice(1, s.line.len())                                            // takes the first off
        s.inside.push(first)
    }
    fn score(mut s: Members, who: cells.Id<Ear>) { s.scores.insert(who, (s.scores.lookup(who) ?? 0) + 1) }

Undoing what another actor did: it may never have done it, may do it only after its time was up, or may have crashed since and
forgotten it. So ask it to undo it in the same way after `Got`, `TooLate` and `Down`. The undo leaves a mark, and what
comes after its own undo is refused. A refusal leaves the same mark, or a first question that was only slow could still take
something after a second one was refused:

    fn take(mut s: Stock, order: u64) -> bool {
        if s.over.contains(order) { return false }
        if s.taken.contains(order) { return true }                                        // asked again
        if s.count == 0 { s.over.insert(order, true); return false }                      // a refusal is final, too
        s.count -= 1
        s.taken.insert(order, true)
        true
    }
    fn put_back(mut s: Stock, order: u64) { s.over.insert(order, true); if s.taken.remove(order) is .Some(_) { s.count += 1 } }

When a second actor is late, do not undo the first yet: the second may still do its part. Undo the second, or ask
it again until there is an answer, which is safe if it knows each `order` as `take` does. Ask again after a pause that grows, with
`ctx.after`.

Several kinds of actor in one pool are listed in an enum, and may then send to and ask each other as above. A shop and
a customer may have the same number.

    @derive(cells.Kinds) pub enum Town { Shop(Shop.Msg), Customer(Customer.Msg) }

    // In `Customer`, where `shop` is an `cells.Id<Stock>`:
    ctx.ask(shop, Shop.msg_sell(me, 5), std.time.seconds(1), Customer.then_bought(shop))

Running some on one node, as in a test. The pool of one kind is an `cells.Pool<Bank.Msg>`, that of several an
`cells.Pool<Town>`:

    test "an account adds up" {
        provide { std.sys.Clock.Live, cells.Room.Plain, std.tasks.Tasks = std.tasks.PoolTasks } {
            let paid = cells.local(cells.Limits {}) { bank: cells.Pool<Bank.Msg> =>
                let one = cells.pool_start(bank, Bank.msg_start())
                cells.pool_send(bank, one, Bank.msg_pay(5))
                cells.settle(bank)
                cells.pool_ask(bank, one, Bank.msg_balance(), std.time.seconds(5))
            }
            assert paid is .Got(5)
        }
    }

`settle` waits until everything sent has been handled and answered, timers of up to a second included. The block runs among other tasks, so it returns what
it finds and the test asserts on that. As a node, a pool is run by `system`, below, or by `serve` (see `apps/actordemo`): then start
actors once `wire_holds` is not 0, as a pool does not know its machine before that.

## Testing

One rule, and Blood looks for a course of events that breaks it: any order of messages, crashes, answers that are late.

    @trials(1000)
    prop "money adds up" {
        let w: cells.World<Bank.Msg> = cells.world()             // several kinds: cells.World<Town>
        for n in 0..3 { let _ = w.start_as(n, Bank.msg_start()) }
        let given = 0
        for _ in 0..1 + Gen.below(5) {
            let amount = 1 + Gen.below(100)
            given += amount
            w.send(Bank.at(1, Gen.below(3)), Bank.msg_pay(amount))
        }
        w.run(cells.Trouble { crash: 0 })
        let found = 0
        for n in 0..3 { found += w.look(Bank.at(1, n), Bank.msg_balance()) }
        w.check(found == given, "the money adds up")
    }

`blood test` tries a thousand courses of events. One that fails is told line by line, with the command that does it again. The same
command with `--engine vm` in place of `--engine native` looks for a shorter one, and prints a `--replay` code for that.

- Only a `prop` can `run` a world, not a `test`. It may do so more than once: what must have arrived before the rest goes in a
  `w.run(cells.no_trouble())` of its own. That, too, lets timers ring.
- What several props share goes in a function that says what it needs:

      fn rules(trouble: cells.Trouble) needs { std.test.Asserts, std.Gen } { let w: cells.World<Town> = cells.world(); .. }
      fn total(mut w: cells.World<Town>) -> u64 { w.look(Bank.at(1, 1), Bank.msg_balance()) + w.look(Bank.at(1, 2), Bank.msg_balance()) }

  and is called as `rules(cells.no_trouble())` and `total(mut w)`. A `Map` is gone through with `for (k, v) in m.entries()`.
- A counter needs its type: `let done: u64 = 0`, then `done += 1`.
- Let `Gen` choose what is done and how much of it (`Gen.below(n)`, `Gen.bool()`), so that a failure can be shortened.
- Write a rule for everything that must not get lost or come from nowhere: money, stock, places, and that nothing stays under
  way. What no rule looks at is not tested. Check too that all goes well without trouble, or a program that refuses everything passes.
- `w.look` takes only what answers, and handles it at once, before any mail, and like any other message it can change the actor or start timers.
  For a function that returns `cells.Later<R>` it gives the `R`, too: what is under way goes on, without trouble, until it is there. Jobs fail in it.
- To ask in the midst of trouble, write an actor for the test that asks and notes the replies, and list it with the others in a second enum:
  `@derive(cells.Kinds) pub enum Tried { Bank(Bank.Msg), Probe(Probe.Msg) }`.
- `Trouble`: `crash` and `slow` happen one time in 10 unless you say otherwise: `crash: 5` is one in 5, and 0 is never. A crashed actor has lost its
  state, so sums hold only with `crash: 0`, or with those that hold the money `steady: [cells.any(Bank.at(1, 1))]`.
- `until: .Some(std.time.seconds(60))` stops a run after a minute, before what comes later: mail is handled, longer timers wait for the next `run`.
- Time stands still until nothing is left to handle, or until `slow` strikes: then it jumps to the next answer that is due or timer that
  rings, however far off. Longer limits do not help against it.
- For actors on several nodes also `overtake: 5`, asks and undos included, and `lose: 5` if they are meant to bear it. Only
  `overtake` lets an undo come before what it undoes, so without it the mark that an undo leaves is not tested.
- Actors that never rest, as with a timer that starts itself again, need `until: .Some(std.time.seconds(60))`. A run that takes
  more than `steps` (20,000) messages fails. Those that ask again at once when it is late can get there with a `slow` below 4.
- Actors with jobs: `w.run_with(trouble, { job => .Some(Disk.perform(job)) })`, with a layer for the test provided. `.None` is a job that fails. `Gen` cannot be
  used in there: let it choose before the run.
- Nobody falls in a `World`, however often it crashes, and nothing runs at the same moment: for those there is `local`.

## Answers that come later

A function that has to ask somebody before it can answer returns `cells.Later<R>`: an answer it has, `cells.now(x)`, or that of the
function named with `then_`, which returns the `R`. The compiler refuses a way through that ends with neither, or with two.

    @derive(cells.Actor)
    pub service Stalls {
        fn start(_me: cells.Id<Stall>) -> Stall { Stall {} }

        fn price(s: Stall, mut ctx: cells.Context<Stall>) -> cells.Later<u64> {
            if s.price > 0 { return cells.now(s.price) }
            ctx.ask(Growers.at(1, 1), Growers.msg_price(), std.time.seconds(2), Stalls.then_priced())
        }
        fn priced(mut s: Stall, reply: cells.Reply<u64>) -> u64 {
            match reply {
                .Got(n) => { s.price = n; n }
                .TooLate | .Down => 0
            }
        }

        fn cheapest(_s: Stall, mut ctx: cells.Context<Stall>) -> cells.Later<u64> {
            let all = [cells.to(Growers.at(1, n), Growers.msg_price()) for n in 1..6]
            ctx.ask_all(all, std.time.seconds(2), Stalls.then_compared())
        }
        fn compared(_s: Stall, replies: Vec<cells.Reply<u64>>) -> u64 {
            let least = 0
            for r in replies { if r is .Got(n) && (least == 0 || n < least) { least = n } }
            least
        }
    }

Whoever asks a stall for its price does so as ever, with `Stalls.msg_price()`, and cannot tell the difference.

- `priced` may return a `Later`, too, and ask on. If the actor crashes on the way, whoever asked first hears `Down`.
- Meanwhile the actor goes on with other messages, so look at the state again: two may ask for the price before the first answer is in.
- Give what is asked on less time than whoever asks has, or the answer comes too late for them.
- An answer that waits for what others do, and not for a question of its own, is owed: `let owed: cells.Owed<u64> = ctx.owe()`, keep it in the state, and return
  `cells.owing(owed)`. Whichever function can answer it does so with `ctx.pay(owed, 7)`. Until then whoever asked waits, for as long as they said.
- One limit for several steps, or parts with limits or types of their own at the same time: ask yourself. Each part is a function of its own
  that returns a `Later`, and `ctx.ask_all([cells.to(ctx.me, Stalls.msg_part(1)), ..], limit, Stalls.then_joined())` joins them.
- What is asked for once and then known for a while: keep it as an `Option` in the state, and clear it with a timer. While the first
  answer is under way nothing is known yet, so whoever comes meanwhile asks as well. Do not tell them that there is none.

Many at once, actors and jobs alike. The list holds `cells.to(id, X.msg_x())` and `cells.job(Disk.job_x())`, which all answer the same type:

| | ends with | its function takes |
|---|---|---|
| `ctx.ask_all(list, within, then)` | the last of them | `replies: Vec<cells.Reply<R>>`, in the order of the list |
| `ctx.ask_some(3, list, within, then)` | the third that is `Got`, or when there cannot be so many | the same |
| `ctx.ask_first(list, within, then)` | the first that is `Got` | `reply: cells.Reply<R>`: `Down` if none was |

- `within` is for all of them together. Those that are missing then, or were not waited for, are `TooLate`, and may still do what they were asked. Their answers are dropped.
- An empty list ends at once: with no replies, or with `Down` for `ask_first`.
- A list that several functions need is a `Vec<cells.Question<u64>>`, for questions that answer a `u64`. Name that type where a `let` holds the list, too.
- They need no `Later`: with a function that returns nothing they are used in any function, as `ctx.ask` is.
- For answers of different types ask one after the other, or let both answer one enum.

What the compiler says when these are mixed up. `Then<Shop, X, Y>` is what `then_x(..)` made: function `x` takes an `X`, and asking gives `Y`:

| | |
|---|---|
| ``expected `cells.Later<u64>`, found `u64` `` | The answer is known here: `cells.now(n)`. |
| ``found `cells.Then<.., cells.Later<u64>>` `` | `x` answers, so `return` what `ctx.ask(..)` gives, from a function that returns `cells.Later<u64>`. If nobody waits for an answer, let `x` return nothing. |
| ``found `cells.Then<.., ()>` `` | An answer is owed here and `x` returns nothing: let it return the answer. |
| ``found `cells.Then<.., cells.Reply<..>, ..>` `` in `ask_all` or `ask_some` | `x` takes `replies: Vec<cells.Reply<R>>`. |
| ``found `cells.Then<.., std.Vec<..>, ..>` `` in `ask` or `ask_first` | `x` takes `reply: cells.Reply<R>`. |
| ``found `[..cells.Asked<..>..]` `` or `Job` | Each in the list is `cells.to(id, X.msg_x())` or `cells.job(..)`. |
| ``found `cells.Asked<..>` `` in `ctx.send`, `pool_send` or `w.send` | That function answers, so it is asked, not sent. |
| ``a `linear` value must be consumed`` | One of two answers is dropped: ask both with `ctx.ask_all`. |

## Files, networks and timers

A function of an actor may not wait for anything. Slow work is a job: a service of its own, whose layer may use what
it likes.

    @derive(cells.Jobs)
    pub shareable service Disk { fn save(path: str, text: str) -> bool }

    layer Disk.Live: Disk needs { std.sys.Fs } {
        fn save(path: str, text: str) -> bool { try { std.sys.write_text(path, text)?; true } catch { _ => false } }
    }

    // In an actor, with `fn saved(mut s: Account, reply: cells.Reply<bool>)`:
    ctx.run(Disk.job_save("a.txt", "text"), std.time.seconds(2), Bank.then_saved())

A job that is still under way when its time is up is stopped: a sleep or a wait for the network ends at once, and its actor hears
`TooLate`. A loop that waits for nothing goes on to its end.

Heavy work goes in a job, too, and can use all cores there. An actor itself does one thing at a time.

    layer Sums.Live: Sums needs { std.tasks.Tasks } {
        fn squares(xs: Vec<u64>) -> Vec<u64> { std.tasks.par_map(xs) { x => x * x } }
    }

`cells.local_with(limits, { job => Disk.perform(job) }) { bank: .. => .. }` runs a pool that does them, `Limits.jobs` (64) at
a time. Each has a thread while it runs, and Blood allows about 250 in a program.

## What must not be lost

Actors live in memory: a crash costs one its state, and when all nodes stop everything is gone. What must outlive that is kept in a database or in files, by
a job, and there is one way to do it. The job decides and saves in one step, so that it does not matter who asks at the same
moment, asks twice, or has forgotten. The actor answers yes only once that is done, and what it remembers only saves it the next question.

    @derive(cells.Jobs)
    pub shareable service Books {
        /// Sells the seat to `who` unless somebody has it, and answers who has it now: 0 if that cannot be told. Safe to ask again.
        fn sell(show: u64, seat: u64, who: u64) -> u64
    }
    layer Books.Files: Books needs { std.sys.Fs } {
        fn sell(show: u64, seat: u64, who: u64) -> u64 {
            let path = "sold/$show-$seat"
            let _ = try std.sys.Fs.make_dir_all("sold")
            // Of all who try, only one makes the file.
            try { let f = std.sys.Fs.open(path, .CreateNew)?; defer std.sys.Fs.close_quiet(move f); std.sys.Fs.write_all(f, std.bytes.of_str("$who").view_of())? } catch { _ => () }
            try { std.num.parse_u64(std.sys.Fs.read_text(path)?)? } catch { _ => 0 }
        }
    }

    @derive(bind.Pack) pub struct Show { owners: Map<u64, u64> = Map.new() }

    @derive(cells.Actor)
    pub service Shows {
        fn start(_me: cells.Id<Show>) -> Show { Show {} }

        fn buy(s: Show, seat: u64, who: u64, mut ctx: cells.Context<Show>) -> cells.Later<bool> {
            if s.owners.lookup(seat) is .Some(o) { return cells.now(o == who) }
            ctx.run(Books.job_sell(ctx.me.number, seat, who), std.time.seconds(5), Shows.then_sold(seat, who))
        }
        fn sold(mut s: Show, reply: cells.Reply<u64>, seat: u64, who: u64) -> bool {
            if reply is .Got(o) && o != 0 { s.owners.insert(seat, o); return o == who }
            false
        }
    }

- Whoever hears `TooLate` or `Down` asks again: the same question gets the same answer. So give the job all that makes it safe to repeat, here `who`,
  and for a payment a number of its own.
- With a database the job is one statement that does nothing the second time, `INSERT OR IGNORE`, and one that reads who has it.
- Never save a sum or a whole state after changing it in memory: two such saves can overtake each other, and one made after a crash saves
  that everything is gone.
- What an actor only remembers for convenience needs none of this.

## The world outside

Asking somebody else, such as a web service, is a job like any other, with Blood's own `http.Client`:

    @derive(cells.Jobs) pub shareable service Prices { fn look(of: str) -> Option<str> }
    layer Prices.Live: Prices needs { http.Client } {
        fn look(of: str) -> Option<str> {
            try { .Some(http.Client.execute(http.ClientRequest.get("https://example.com/price/$of"))?.filter_status_ok()?.text()?) } catch { _ => .None }
        }
    }

and in the actor `ctx.run(Prices.job_look("tea"), std.time.seconds(10), Shops.then_seen())`. Each job that waits has a thread, and a program has about 250 of them. Allow 100 at a
time or fewer, as two releases run side by side for a moment: the others wait for their turn. A key belongs in the layer, where no actor sees it.

How anything gets in is up to you: an API, a clock, a queue. From there `cells.pool_send(p, id, msg)` tells an actor something, and `cells.pool_ask(p, id, msg, within)` waits for its answer.

## Children

An actor looks after those that it starts:

    fn start(_me: cells.Id<Plan>, mut ctx: cells.Context<Plan>) -> Plan {       // in the service `Team`
        Plan { writer: ctx.start(Member.msg_start("Ann")), reader: ctx.start(Member.msg_start("Bob")) }
    }

That answers the id, which is the child's for as long as the parent has it: a child that crashes starts again as who it was. Nothing else has to be said. They are on the machine of their parent.

- A child that is stopped, or stops itself, is nobody's child any more, and is not started again. The parent hears of that if it watches it.
- A parent that is stopped or crashes takes its children along. After a crash its `start` is called again, and starts new ones.
- A child that crashes more than `Limits.max` times in a row within `Limits.window` has **fallen**. It starts afresh all the same, and `child_fell(mut s, child: cells.AnyId)` tells the parent, if it has such a
  function. `cells.any(id)` makes an `cells.AnyId` of any id, to compare it with.
- If children fall more than 3 times within 5 seconds, the parent falls itself: it starts afresh with new children, and its own parent sees to that. One that has no parent does so after a second.

**Children that must outlive a crash of whoever uses them get a parent that does nothing else**: a service with no more than a `start`, as above, and a function that answers their ids. With nothing to do it has
nothing to crash on. Those that only help with the work of one actor are its own children, and go when it does.

What an actor had outside of Blood, such as a command that runs or a request to another machine, may go on after it has crashed or was stopped: nobody can promise otherwise. So whoever does such a thing makes
sure that it can be begun again, for instance under a number that stays the same.

Where one child is no use without another, the parent says so, and then every crash counts as a fall:

    fn family() -> cells.Family { cells.Family { how: .All } }      // all children start afresh; `.Rest`: that one and those started after it

With `max` and `window` it says what is too often.

A machine that dies takes whole trees with it. So give the one at the top a name ([marrow](https://github.com/Maplesoup/blood-marrow)): it is started on another machine, and its `start` makes the rest of the tree there.

## A new release while it runs

`release` changes a program for its next release without a stop: see [[graft](https://github.com/Maplesoup/blood-graft)](https://github.com/Maplesoup/blood-graft) for how. With actors, both
releases run for a moment, and actors of the old one go over to the new one on the same machine, a group at a time, with their mail and state. Their ids stay the same. A program with actors is its
actors, the list of their kinds, and `run`. Its `package.blood` is
`Package { name: "shop", deps: [Dep { name: "graft" }, Dep { name: "cells", allow_ffi: true }] }`:

```blood
@derive(cells.Kinds) pub enum All { Shop(Shop.Msg), Till(Till.Msg) }

pub fn run(seat: graft.Seat) needs { cells.Host } {
    cells.system<All>(seat, 100_000u64, cells.Limits {}) { p =>             // room for that many actors on a node
        // Beside the actors, in every release and on every machine: this one's till, whether it is new or from the release before.
        let till = cells.pool_start_as(p, 1, Till.msg_start())
        // It may go on until the release ends, and do what an actor cannot: wait, or look at files.
        while !cells.pool_over(p) {
            if std.sys.Fs.exists("close") ?? false { cells.pool_send(p, till, Till.msg_shut()) }
            if cells.pool_ask(p, till, Till.msg_sold(), std.time.seconds(5)) is .Got(n) { let _ = try std.sys.write_text("sold", "$n\n") }
            std.time.sleep(std.time.seconds(1))
        }
    }
}
```

```sh
graft build shop                 # makes releases/shop-1.so, or says what is missing
graft run                        # stays, and runs what was in charge here last, else the newest; ctrl-C or `kill` ends it
graft upgrade releases/shop-2.so # a trial of 10 seconds, then the old one ends
graft rollback
```

`cells.Host` is the machine, as `graft.Host` is: files, network, clock and so on. Each kind of actor is a part, in a library of its own that stays the same until its code changes. A kind that the list does
not have is asked for by name when a release is built. All actors go over to the new release, whether it has their code or not.

**On several nodes** the same orders are for all of them, given to any one:

```sh
graft key; graft group         # once, before release 1: copy graft.pub and .graft/group to every node, .graft/key to none
graft build shop
graft run --at 10.0.0.1                                           # the first node; each has a folder of its own
graft run --at 10.0.0.2 --join 10.0.0.1:7900                      # any other: it gets its number and the library
graft upgrade releases/shop-2.so
graft run                        # starts a node again that was stopped, as the one it was, with what the others run
graft forget 3                   # a node that will not come back
```

Every node first gets the release and says whether it can take it: the same Blood, a good signature, memory for both, and able to reach the
others. If one says no or nothing, nothing changes. Then one node after the
other has its trial, and if one does badly, or does badly later, all go back. A node that was away gets the release that the others run when it
starts again. If the node that carries it out dies, a trial under way is taken back; give the order again to any other.

**When a state changes**, `graft build shop` writes `shop/history/change.blood` and stops: for each type that changed, a function `.._up` that
makes the old one into the new one and a function `.._down` back, also for types inside lists, options and maps. What is the
same is filled in. What you must decide says `fill_in(..)`, and does not compile until you have:

```blood
pub fn shelf_up(move s: shop.last.Shelf) -> shop.Shelf {
    let shop.last.Shelf { left, name } = move s
    shop.Shelf {
        left,
        name,
        // `currency: str` is new: say what it is for one that has none.
        currency: "GBP",
    }
}
```

Names are written in full there: `shop.Shelf`, `Shop.at` as `shop.Shop.at`. Ids stay as they are, whatever changes in the actors that they are for.
Steps only turn one value into another: they send nothing and ask nothing. `--for-good Shop` writes no way back for that kind,
and then there is no `rollback`. Never change `past.blood`, `last.blood`, `parts.txt` or `1.txt` and so on there; keep them with the code.

**Messages keep their meaning.** Both releases send them during the change, so what a message takes and answers stays as it
is: give a changed one a new name, and remove the old one a release later. `graft build` refuses anything else, and also a
kind that is gone. One that only the new release knows waits until its actor has gone over. After a rollback nobody is left who knows it, and
it is dropped. A new kind of actor just comes along; a question to one may wait for as long as the change takes, so give it a limit of a minute or so if `TooLate` would do harm.

**What is checked.** The new release gets all actors for its trial, and `up` and `down` are tried on each as it comes. The trial is taken back by
itself, watched or not, when a step crashes, what runs beside the actors crashes, an actor cannot be read or crashes on message after message, or more than five crash and more than
twice as many as meanwhile in the release before. An actor whose step crashes is not touched: it goes back as it was. One that crashed on
trial goes back as it was when the new release got it: it loses what it did during the trial, and nothing from before.

- What `down` leaves out is lost when you go back, and so are actors of a kind that only the new release has.
- An actor goes over between two messages, never during one, and the 64 groups go whole. One message that computes for a second
  holds up its group for that second. Split long work over several messages.
- The old release stays until its last question and timer is done, however long that takes.
- What runs beside the actors goes on in the old release until that has finished, so for a moment both do it, also on a trial.
- What runs beside the actors is run again a second after it has crashed.
- Each release stays in memory until the program ends: a few megabytes, and more with many actors.
- Connections of a server of your own beside the actors do not move: let the old one finish them.
- What actors on different nodes tell each other is not encrypted, and not proved to come from a node: keep these ports, 7900 to 7904 and up, to a
  network of your own. Orders for releases are proved, with `.graft/group`, though not encrypted either.
- Linux only.

## Parts

- `api.blood`: what a writer of actors uses. `derive.blood`: how a service becomes an actor.
- `mailbox.blood`: how messages reach an actor. `pool.blood`: workers, crashes, and opening, closing and emptying shards.
- `cluster.blood`: membership and ordered links. `grid.blood`: where a message goes, and which of two releases on a machine has which shard. Neither has
  a socket, thread or clock, so their tests run whole clusters on a simulated network.
- `world.blood`: the pretend world for tests.
- `birth.blood`: numbers for actors that are started.
- `tree.blood`: children: who starts afresh when one falls.
- `sim_tests.blood`: the pool run by one thread in an order that a test draws, so that a failure can be repeated.
- `node.blood`: the pool, the grid and real sockets together.
- `system.blood`: a whole system as a program, for `graft run`. `record.blood`: what a program says it is made of, and
  `steps.blood`: what a migration is written with.
- `apps/graft/region.c`: memory regions, linked into the program, for it and every library that it loads. Blood's own reuse of
  freed blocks has to be off, which the first pool sees to. It ends a program where Blood had threads before that.

    sh pkg/cells/check.sh            # every test, compiled once
    sh pkg/cells/check.sh 100        # and with a hundred seeds
    blood test pkg/cells/sim_tests.blood --trials 5000
    sh apps/bank/check_nodes.sh                      # real machines: messages, starts, a kill under load
    sh apps/actordemo/hosts/build.sh                 # and how fast it is: hops and questions between nodes
    bash apps/actordemo/hosts/hop_cluster.sh; bash apps/actordemo/hosts/ask_cluster.sh

What to know:

- Actors run on as many threads as there are cores, or `Limits.workers`. These are beside the ones of Blood's own tasks, so a
  handler that takes long keeps no timer or other actor waiting, and `BLOOD_THREADS` need not be set.
- A message is handled at most once, unless `retry` is set and the actor crashed on it. Messages from one
  sender can change places while their actor goes over to a new release.
- A node that dies takes with it its actors and the messages on their way to it.
- One thread of a node watches all that comes in and another does the waiting for what goes out, so a node can talk to every
  other in the cluster (127 machines). It has about 36 threads in all.
- Messages between nodes that are ready at the same moment share a frame, and none waits for company. A worker with
  nothing else to do writes its own to the connection. While a worker sleeps, the thread that reads a message
  runs the actor it is for, and another goes on reading if that takes more than 10ms or so.
- `NodeSpec.window` (1,024) is how many may be on their way to one node: more for a longer way, fewer to lose less.
- `Limits.spin` keeps such a thread awake for so long after a message. 20us halved a lone hop with a core for every
  node (13us to 6.5us), and made it slower with fewer cores than nodes.
- An actor that sends to a kind which its pool does not list crashes.
- A job that is too late may have done its work or part of it. Make it safe to do twice before asking for it again.
- Asks and timers live on the node where they were made, and are lost if it dies.
