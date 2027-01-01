# Three nodes share ACCOUNTS processes, and the first sends PAY payments to them, as in `bench_cluster.sh`; then one
# message at a time hops HOPS times between random accounts.
#   elixir --sname a --cookie x cluster.exs PAY ACCOUNTS HOPS [backup]
# Bare processes and ready-made pids: the least Elixir can do. With `backup`, an account that has gone through its
# mailbox sends its state to a process on another node; without, a node that dies takes its accounts' states with it.
defmodule C do
  def account(paid, twin) do
    receive do
      {:pay, n} -> more(paid + n, twin)
      {:twin, t} -> account(paid, t)
      {:total, from} -> send(from, {:paid, paid}); account(paid, twin)
      {:hop, 0, _, _, from} -> send(from, :done); account(paid, twin)
      {:hop, k, x, n, from} -> hop(k, x, n, from); account(paid, twin)
    end
  end
  # Whatever has already come is worked off before the state is copied, once.
  defp more(paid, nil), do: account(paid, nil)
  defp more(paid, twin) do
    receive do {:pay, n} -> more(paid + n, twin) after 0 -> send(twin, {:keep, paid}); account(paid, twin) end
  end
  def hop(k, x, n, from) do
    import Bitwise
    x = bxor(x, (x &&& 0x3FFFFFFFFFFF) <<< 13); x = bxor(x, x >>> 7); x = bxor(x, (x &&& 0x3FFFFFFFFFF) <<< 17)
    send(elem(:persistent_term.get(:all), rem(x >>> 11, n)), {:hop, k - 1, x, n, from})
  end
  def twin(s), do: (receive do {:keep, p} -> twin(p); {:kept, from} -> send(from, {:paid, s}); twin(s) end)
  def start(n), do: for(_ <- 1..n, do: spawn(C, :account, [0, nil]))
  def start_twins(n), do: for(_ <- 1..n, do: spawn(C, :twin, [0]))
  def know(all), do: :persistent_term.put(:all, all)
  def pay(0, _, _), do: :ok
  def pay(k, all, n), do: (send(elem(all, rem(k, n)), {:pay, 1}); pay(k - 1, all, n))
  def sum(0, s), do: s
  def sum(k, s), do: (receive do {:paid, p} -> sum(k - 1, s + p) end)
end
[pay, accounts, hops | rest] = System.argv()
[pay, accounts, hops] = Enum.map([pay, accounts, hops], &String.to_integer/1)
[_, host] = String.split(Atom.to_string(node()), "@")
flags = System.get_env("PEER_FLAGS", "")
others = for s <- ["p1", "p2"] do
  Port.open({:spawn_executable, System.find_executable("elixir")}, args: ["--sname", s, "--cookie", "x"] ++ (if flags == "", do: [], else: ["--erl", flags]) ++ ["-e", "Process.sleep(:infinity)"])
  String.to_atom(s <> "@" <> host)
end
wait = fn f, b -> if Node.connect(b) != true do Process.sleep(100); f.(f, b) end end
Enum.each(others, &wait.(wait, &1)); Process.sleep(1000)
src = File.read!(__ENV__.file); [_, body] = String.split(src, "defmodule C do", parts: 2); [body, _] = String.split(body, "\nend\n", parts: 2)
Code.compiler_options(ignore_module_conflict: true)
[{m, bin}] = Code.compile_string("defmodule C do" <> body <> "\nend")
for b <- others, do: {:module, _} = :erpc.call(b, :code, :load_binary, [m, ~c"c", bin])
nodes = [node() | others]; each = div(accounts, 3) + 1
lists = for b <- nodes, do: :erpc.call(b, C, :start, [each])
all = lists |> Enum.zip() |> Enum.flat_map(&Tuple.to_list/1) |> List.to_tuple()
for b <- nodes, do: :erpc.call(b, C, :know, [all])
if rest == ["backup"] do
  twins = for b <- tl(nodes) ++ [node()], do: :erpc.call(b, C, :start_twins, [each])
  for {l, t} <- Enum.zip(lists, twins), {p, q} <- Enum.zip(l, t), do: send(p, {:twin, q})
end
Process.sleep(500); n = tuple_size(all); me = self()
for r <- 1..5 do
  t = System.monotonic_time(:nanosecond)
  C.pay(pay, all, accounts); t1 = System.monotonic_time(:nanosecond)
  for p <- Tuple.to_list(all), do: send(p, {:total, me})
  ^pay = div(C.sum(n, 0), r)
  t2 = System.monotonic_time(:nanosecond)
  IO.puts("  #{r}: #{pay} payments, sent in #{Float.round((t1 - t) / 1.0e9, 2)}s, all there after #{Float.round((t2 - t) / 1.0e9, 2)}s")
end
for r <- 1..3, hops > 0 do
  t = System.monotonic_time(:nanosecond); C.hop(hops, 0x9E3779B9, n, me); receive do :done -> :ok end
  IO.puts("  #{r}: one message hopping: #{Float.round((System.monotonic_time(:nanosecond) - t) / 1000 / hops, 1)}us a hop")
end
for b <- others, do: :erpc.cast(b, :erlang, :halt, [])
