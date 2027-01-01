// The workloads of bench.blood and crunch.blood in Pony. Run: pony WORKLOAD [N...]
use "time"
use "collections"
use "path:/tmp/ponylib"
use "lib:actorlab_natives"
use @actorlab_c_add[U64](a: U64, b: U64)
use @actorlab_c_sum[F64](x: Pointer[F64] tag, n: USize)
use @actorlab_c_scale[None](x: Pointer[F64] tag, n: USize, by: F64)
use @printf[I32](fmt: Pointer[U8] tag, ...)
use @actorlab_rss_kb[U64]()

actor Idle
  let _m: Main
  var _count: U64 = 0
  new create(m: Main) => _m = m
  be add(n: U64) => _count = _count + n; _m.tick()

actor Node
  let _m: Main
  var _next: (Node | None) = None
  var _all: Array[Node] val = recover val Array[Node] end
  var _count: U64 = 0
  new create(m: Main) => _m = m
  be link(n: Node) => _next = n; _m.tick()
  be know(a: Array[Node] val) => _all = a; _m.tick()
  be token(left: U64) =>
    _count = _count + 1
    if left == 0 then _m.tick() else match _next | let n: Node => n.token(left - 1) end end
  be hop(left: U64, x: U64) =>
    _count = _count + 1
    if left == 0 then _m.tick() else
      var y = x xor (x << 13)
      y = y xor (y >> 7)
      y = y xor (y << 17)
      try _all((y >> 11).usize() % _all.size())?.hop(left - 1, y) end
    end
  be data(left: U64, d: Array[U8] iso) =>
    _count = _count + d.size().u64()
    if left == 0 then _m.tick() else match _next | let n: Node => n.data(left - 1, consume d) end end

actor Hog
  var x: U64 = 88172645463325252
  be go(m: Main, n: U64) =>
    var i: U64 = 0
    while i < n do
      x = x xor (x << 13); x = x xor (x >> 7); x = x xor (x << 17)
      i = i + 1
    end
    m.hogged(x)

actor Probe
  be hit(m: Main, sent: U64) => m.delay(Time.nanos() - sent)

class _Pulse is TimerNotify
  let _m: Main
  new iso create(m: Main) => _m = m
  fun ref apply(t: Timer, c: U64): Bool => _m.pulse(); true

actor Main
  var _want: U64 = 0
  var _t: U64 = 0
  var _hops: U64 = 0
  var _phase: U8 = 0
  var _kind: String = ""
  var _nodes: Array[Node] = Array[Node]
  var _idles: Array[Idle] = Array[Idle]
  var _a: Array[U64] = Array[U64]
  var _delays: Array[U64] = Array[U64]
  var _probes: Array[Probe] = Array[Probe]
  let _timers: Timers = Timers
  var _sent: U64 = 0

  new create(env: Env) =>
    try _kind = env.args(1)? end
    for i in Range[USize].till(2, env.args.size()) do try _a.push(env.args(i)?.u64()?) end end
    match _kind
    | "idle" =>
      let n = _arg(0); let r0 = @actorlab_rss_kb()
      _t = Time.nanos()
      _idles = Array[Idle](n.usize())
      for i in Range[U64].till(0, n) do _idles.push(Idle(this)) end
      let t1 = Time.nanos()
      @printf("spawn=%.1fms %llu B/actor\n".cstring(), (t1 - _t).f64() / 1e6, ((@actorlab_rss_kb() - r0) * 1024) / n)
      _want = n; _t = t1
      for i in _idles.values() do i.add(1) end
    | "crunch" => Crunch()
    | "hog" =>
      let hogs = _arg(0)
      for i in Range[USize].till(0, 100) do _probes.push(Probe) end
      _want = 1000 + hogs
      for i in Range[U64].till(0, hogs) do Hog.go(this, 700_000_000) end
      _t = Time.nanos()
      _timers(Timer(_Pulse(this), 100_000, 100_000))
    else
      for i in Range[USize].till(0, _arg(0).usize()) do _nodes.push(Node(this)) end
      _want = _nodes.size().u64()
      if _kind == "hop" then
        let all: Array[Node] iso = recover Array[Node] end
        for n in _nodes.values() do all.push(n) end
        let v: Array[Node] val = consume all
        for n in _nodes.values() do n.know(v) end
      elseif _kind == "hop8" then
        // Each actor knows 8 peers spread over the rest, not all of them.
        var x: U64 = 88172645463325252
        for n in _nodes.values() do
          let some: Array[Node] iso = recover Array[Node] end
          for k in Range[U64].till(0, 8) do
            x = x xor (x << 13); x = x xor (x >> 7); x = x xor (x << 17)
            try some.push(_nodes((x >> 11).usize() % _nodes.size())?) end
          end
          n.know(consume some)
        end
      else
        for i in Range[USize].till(0, _nodes.size()) do try _nodes(i)?.link(_nodes((i + 1) % _nodes.size())?) end end
      end
    end

  fun _arg(i: USize): U64 => try _a(i)? else 1 end

  be tick() =>
    _want = _want - 1
    if _want > 0 then return end
    if _kind == "idle" then
      @printf("one message each=%.1fms rss=%lluMB\n".cstring(), (Time.nanos() - _t).f64() / 1e6, @actorlab_rss_kb() / 1024)
      return
    end
    if _phase == 1 then
      let ns = Time.nanos() - _t
      @printf("%.1fms %.3f us/hop\n".cstring(), ns.f64() / 1e6, ns.f64() / 1e3 / _hops.f64())
      return
    end
    _phase = 1
    _hops = _arg(1)
    let toks = _arg(2)
    _want = if _kind == "data" then 1 else toks end
    if _kind == "data" then
      let d: Array[U8] iso = recover Array[U8].init(7, toks.usize()) end
      _t = Time.nanos()
      try _nodes(0)?.data(_hops - 1, consume d) end
    else
      _t = Time.nanos()
      for i in Range[U64].till(0, toks) do
        try
          if (_kind == "hop") or (_kind == "hop8") then _nodes((i % _nodes.size().u64()).usize())?.hop((_hops / toks) - 1, (i + 1) * 0x9E3779B9)
          else _nodes(((i * _nodes.size().u64()) / toks).usize())?.token((_hops / toks) - 1) end
        end
      end
    end

  // Stamped with when each probe was due: a stalled scheduler stalls the sender too, and stamping
  // the late send would hide the wait. The 0.1 ms timer adds up to about that much to every delay.
  be pulse() =>
    let now = Time.nanos()
    while (_sent < 1000) and ((_t + ((_sent + 1) * 600_000)) <= now) do
      _sent = _sent + 1
      try _probes((_sent % 100).usize())?.hit(this, _t + (_sent * 600_000)) end
    end
  be delay(ns: U64) => _delays.push(ns); _hog_done()
  be hogged(x: U64) => if x == 0 then @printf("!".cstring()) end; _hog_done()
  fun ref _hog_done() =>
    _want = _want - 1
    if _want == 0 then
      _timers.dispose()
      Sort[Array[U64], U64](_delays)
      try @printf("probe delay: median=%lluus p99=%lluus max=%lluus\n".cstring(), _delays(500)? / 1000, _delays(990)? / 1000, _delays(999)? / 1000) end
    end

primitive Crunch
  fun apply() =>
    let xs = Array[F64](1_000_000)
    for r in Range[USize].till(0, 7) do
      var t = Time.nanos()
      _show("mandelbrot 400x400", t, mandel(400, 200).f64())
      t = Time.nanos()
      _show("matrix multiply 256", t, try matmul(256)? else -1 end)
      t = Time.nanos()
      _show("primes to 2M", t, try sieve(2_000_000)?.f64() else -1 end)
      t = Time.nanos()
      _show("integer mixing 20M", t, (mix(20_000_000) % 1_000_003).f64())
      t = Time.nanos()
      var acc: U64 = 0
      var i: U64 = 0
      while i < 10_000_000 do acc = @actorlab_c_add(acc, i); i = i + 1 end
      _show("10M tiny C calls", t, acc.f64())
      xs.clear()
      i = 0
      while i < 1_000_000 do xs.push((i % 1000).f64() + 0.5); i = i + 1 end
      t = Time.nanos()
      _show("C sums 1M floats", t, @actorlab_c_sum(xs.cpointer(), xs.size()))
      t = Time.nanos()
      @actorlab_c_scale(xs.cpointer(), xs.size(), 2.0)
      _show("C scales 1M floats", t, try xs(999_999)? else -1 end)
      t = Time.nanos()
      var own: F64 = 0
      for v in xs.values() do own = own + v end
      _show("own loop sums 1M floats", t, own)
    end
  fun _show(name: String, t: U64, v: F64) =>
    let ns = Time.nanos() - t
    @printf("%s;%.3f;%.3f\n".cstring(), name.cstring(), ns.f64() / 1e6, v)
  fun mandel(n: U64, max: U64): U64 =>
    var total: U64 = 0
    var py: U64 = 0
    while py < n do
      var px: U64 = 0
      while px < n do
        let cr = ((px.f64() / n.f64()) * 3.0) - 2.0
        let ci = ((py.f64() / n.f64()) * 2.0) - 1.0
        var x: F64 = 0
        var y: F64 = 0
        var k: U64 = 0
        while (k < max) and (((x * x) + (y * y)) <= 4.0) do
          let t = ((x * x) - (y * y)) + cr
          y = (2.0 * x * y) + ci
          x = t
          k = k + 1
        end
        total = total + k
        px = px + 1
      end
      py = py + 1
    end
    total
  fun matmul(n: USize): F64 ? =>
    let a = Array[F64](n * n); let b = Array[F64](n * n); let c = Array[F64].init(0, n * n)
    for i in Range[USize].till(0, n * n) do a.push((i % 7).f64() + 0.5); b.push((i % 5).f64() + 0.25) end
    var i: USize = 0
    while i < n do
      var k: USize = 0
      while k < n do
        let r = a((i * n) + k)?
        var j: USize = 0
        while j < n do c((i * n) + j)? = c((i * n) + j)? + (r * b((k * n) + j)?); j = j + 1 end
        k = k + 1
      end
      i = i + 1
    end
    var s: F64 = 0
    for v in c.values() do s = s + v end
    s
  fun sieve(n: USize): U64 ? =>
    let m = Array[U8].init(0, n + 1)
    var count: U64 = 0
    var i: USize = 2
    while i <= n do
      if m(i)? == 0 then
        count = count + 1
        var j = i * i
        while j <= n do m(j)? = 1; j = j + i end
      end
      i = i + 1
    end
    count
  fun mix(steps: U64): U64 =>
    var x: U64 = 0x9E3779B9
    var i: U64 = 0
    while i < steps do
      x = x xor ((x and 0x3FFFFFFFFFFF) << 13)
      x = x xor (x >> 7)
      x = x xor ((x and 0x3FFFFFFFFFF) << 17)
      i = i + 1
    end
    x
