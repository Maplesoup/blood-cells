# The same workloads on BEAM. Run: elixir bench.exs   (uses bare processes unless a line says GenServer)
defmodule W do
  def ms(f) do t = System.monotonic_time(:nanosecond); r = f.(); {(System.monotonic_time(:nanosecond) - t) / 1.0e6, r} end
  def idle(main, count) do receive do {:add, n} -> send(main, :ok); idle(main, count + n) end end
  def ring(main, next, count) do
    receive do
      {:next, p} -> ring(main, p, count)
      {:token, 0} -> send(main, :done); ring(main, next, count + 1)
      {:token, k} -> send(next, {:token, k - 1}); ring(main, next, count + 1)
      {:data, 0, _} -> send(main, :done); ring(main, next, count)
      {:data, k, d} -> send(next, {:data, k - 1, d}); ring(main, next, count + 1)
    end
  end
  # A 59-bit generator, so no step needs a bignum.
  def hop(main, all, n, c) do
    import Bitwise
    receive do
      {:hop, 0, _} -> send(main, :done); hop(main, all, n, c + 1)
      {:hop, k, x} ->
        x = bxor(x, (x &&& 0x3FFFFFFFFFFF) <<< 13); x = bxor(x, x >>> 7); x = bxor(x, (x &&& 0x3FFFFFFFFFF) <<< 17)
        send(elem(all, rem(x >>> 11, n)), {:hop, k - 1, x}); hop(main, all, n, c + 1)
    end
  end
  def mkring(n) do
    me = self()
    ps = for _ <- 1..n, do: spawn(fn -> ring(me, nil, 0) end)
    Enum.zip(ps, tl(ps) ++ [hd(ps)]) |> Enum.each(fn {p, q} -> send(p, {:next, q}) end)
    ps
  end
  def wait(0), do: :ok
  def wait(k), do: (receive do m when m in [:ok, :done] -> wait(k - 1) end)
  def spin(0, x), do: x
  def spin(n, x) do
    import Bitwise
    x = bxor(x, x <<< 13 &&& 0x7FFFFFFFFFFFFFF); x = bxor(x, x >>> 7); x = bxor(x, x <<< 17 &&& 0x7FFFFFFFFFFFFFF)
    spin(n - 1, x)
  end
  def probe(main) do receive do {:probe, t} -> send(main, {:delay, System.monotonic_time(:nanosecond) - t}); probe(main) end end
end
defmodule S do
  use GenServer
  def start_link(a), do: GenServer.start_link(__MODULE__, a, name: :crasher)
  def init(a), do: {:ok, a}
  def handle_cast(:boom, _), do: exit(:kaboom)
  def handle_call(:ping, _, s), do: {:reply, :pong, s}
end
Logger.configure(level: :none)
for _ <- 1..3 do
  n = 100_000; me = self(); :erlang.garbage_collect()
  m0 = :erlang.memory(:processes); 
  {t, ps} = W.ms(fn -> for _ <- 1..n, do: spawn(fn -> W.idle(me, 0) end) end)
  m1 = :erlang.memory(:processes)
  {t2, _} = W.ms(fn -> Enum.each(ps, &send(&1, {:add, 1})); W.wait(n) end)
  IO.puts("idle 100k: spawn=#{round(t)}ms #{div(m1 - m0, n)} B/process, one message each=#{round(t2)}ms")
  Enum.each(ps, &Process.exit(&1, :kill))
end
for {hops, toks} <- [{1_000_000, 1}, {1_000_000, 100}, {4_000_000, 1000}], _ <- 1..3 do
  ps = W.mkring(1000); step = div(1000, toks)
  {t, _} = W.ms(fn -> for i <- 0..(toks - 1), do: send(Enum.at(ps, i * step), {:token, div(hops, toks) - 1}); W.wait(toks) end)
  IO.puts("ring hops=#{hops} tokens=#{toks}: #{Float.round(t * 1000 / hops, 3)} us/hop"); Enum.each(ps, &Process.exit(&1, :kill))
end
for {hops, toks} <- [{1_000_000, 1}, {4_000_000, 100}, {4_000_000, 1000}], _ <- 1..3 do
  me = self(); n = 1000
  ps = for _ <- 1..n, do: spawn(fn -> receive do {:all, t} -> W.hop(me, t, n, 0) end end)
  t = List.to_tuple(ps); Enum.each(ps, &send(&1, {:all, t}))
  {t, _} = W.ms(fn -> for i <- 0..(toks - 1), do: send(elem(t, rem(i, n)), {:hop, div(hops, toks) - 1, (i + 1) * 0x9E3779B9}); W.wait(toks) end)
  IO.puts("random hops=#{hops} in flight=#{toks}: #{Float.round(t * 1000 / hops, 3)} us/hop"); Enum.each(ps, &Process.exit(&1, :kill))
end
for {name, d, hops} <- [{"16B binary", :binary.copy(<<7>>, 16), 100_000}, {"1MB binary", :binary.copy(<<7>>, 1_048_576), 100_000}, {"list of 65536 ints (1MB)", Enum.to_list(1..65536), 2_000}], _ <- 1..3 do
  ps = W.mkring(100)
  {t, _} = W.ms(fn -> send(hd(ps), {:data, hops - 1, d}); W.wait(1) end)
  IO.puts("data ring #{name}: #{Float.round(t * 1000 / hops, 3)} us/hop"); Enum.each(ps, &Process.exit(&1, :kill))
end
for _ <- 1..3 do
  {:ok, sup} = Supervisor.start_link([%{id: S, start: {S, :start_link, [0]}}], strategy: :one_for_one, max_restarts: 1_000_000, max_seconds: 1)
  k = 10_000
  {t, _} = W.ms(fn -> for _ <- 1..k do p = Process.whereis(:crasher); r = Process.monitor(p); GenServer.cast(p, :boom); receive do {:DOWN, ^r, _, _, _} -> :ok end
    w = fn w -> case Process.whereis(:crasher) do nil -> :erlang.yield(); w.(w); ^p -> :erlang.yield(); w.(w); q -> q end end; w.(w) end end)
  IO.puts("GenServer crash+restart: #{Float.round(t * 1000 / k, 2)} us each"); Supervisor.stop(sup)
end
for hogs <- [1, 2], _ <- 1..2 do
  me = self(); hs = for _ <- 1..hogs, do: spawn(fn -> W.spin(2_000_000_000, 88172645463) end)
  ps = for _ <- 1..100, do: spawn(fn -> W.probe(me) end)
  for j <- 0..999 do send(Enum.at(ps, rem(j, 100)), {:probe, System.monotonic_time(:nanosecond)}); Process.sleep(1) end
  ds = for(_ <- 1..1000, do: (receive do {:delay, x} -> x end)) |> Enum.sort()
  IO.puts("hogs=#{hogs}: probe delay median=#{div(Enum.at(ds, 500), 1000)}us p99=#{div(Enum.at(ds, 990), 1000)}us max=#{div(List.last(ds), 1000)}us")
  Enum.each(hs ++ ps, &Process.exit(&1, :kill))
end
