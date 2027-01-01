# Distributed Elixir on one machine: elixir --sname a --cookie x dist.exs
{:ok, _} = :application.ensure_all_started(:crypto)
[_, host] = String.split(Atom.to_string(node()), "@")
exe = System.find_executable("elixir")
Port.open({:spawn_executable, exe}, args: ["--sname", "b", "--cookie", "x", "-e", "Process.sleep(:infinity)"])
b = String.to_atom("b@" <> host)
wait = fn f -> if Node.connect(b) != true do Process.sleep(100); f.(f) end end
wait.(wait); Process.sleep(500)
defmodule D do
  def bounce(0, main, _), do: send(main, :done)
  def bounce(_, main, _) do receive do {:v, 0, _, _} -> send(main, :done); {:v, k, from, d} -> send(from, {:v, k - 1, self(), d}); bounce(k, main, d) end end
  def count(0, main), do: send(main, :done)
  def count(n, main) do receive do {:add, _} -> count(n - 1, main) end end
end
{m, bin, f} = :code.get_object_code(D) |> then(fn :error -> {D, nil, nil}; x -> x end)
[{m, bin}] = if bin, do: [{m, bin}], else: Code.compile_string(File.read!(__ENV__.file) |> String.split("defmodule D do") |> Enum.at(1) |> String.split("\nend\n") |> hd() |> then(&("defmodule D do" <> &1 <> "\nend")))
{:module, _} = :erpc.call(b, :code, :load_binary, [m, f || ~c"d", bin])
me = self()
for r <- 1..2, {name, n, d} <- [{"small", 20_000, ""}, {"1MB binary", 400, :binary.copy(<<7>>, 1_048_576)}, {"1MB list", 40, Enum.to_list(1..65536)}] do
  p = Node.spawn(b, D, :bounce, [-1, me, nil]); q = spawn(D, :bounce, [-1, me, nil])
  t = System.monotonic_time(:nanosecond); send(p, {:v, n, q, d}); receive do :done -> :ok end
  IO.puts("#{r} #{name}: #{Float.round((System.monotonic_time(:nanosecond) - t) / 1000 / n, 1)} us one way")
end
for r <- 1..2 do
  n = 300_000; p = Node.spawn(b, D, :count, [n, me]); t = System.monotonic_time(:nanosecond)
  for _ <- 1..n, do: send(p, {:add, 1}); receive do :done -> :ok end
  IO.puts("#{r} flood: #{round(n / ((System.monotonic_time(:nanosecond) - t) / 1.0e9))} a second")
end
:erpc.cast(b, :erlang, :halt, [])
