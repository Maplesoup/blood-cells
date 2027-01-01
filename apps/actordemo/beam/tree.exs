# FAMILIES supervisors (one_for_all) under one, four GenServers each. One of each four crashes by dividing by zero, as
# in `actordemo tree`. Done when every restarted child has run its init.   elixir tree.exs FAMILIES
defmodule Acc do
  use GenServer
  def start_link({f, k, main}), do: GenServer.start_link(__MODULE__, {f, k, main})
  def init({f, k, main}) do
    if k == 2, do: :ets.insert(:second, {f, self()})
    send(main, :up); {:ok, {0, 0}}
  end
  def handle_cast({:pay, n}, {paid, seen}), do: {:noreply, {paid + n, seen + 1}}
  def handle_cast({:bust, size}, {_, seen}), do: {:noreply, {div(100, length(Enum.to_list(1..size)) - size), seen}}
end
defmodule Fam do
  use Supervisor
  def start_link({f, main}), do: Supervisor.start_link(__MODULE__, {f, main})
  def init({f, main}), do: Supervisor.init((for k <- 1..4, do: Supervisor.child_spec({Acc, {f, k, main}}, id: k)), strategy: :one_for_all)
end
Logger.configure(level: :none)
:ets.new(:second, [:public, :named_table, read_concurrency: true])
[n] = System.argv() |> Enum.map(&String.to_integer/1)
me = self()
wait = fn w, k -> if k > 0 do receive do :up -> w.(w, k - 1) end end end
{:ok, _} = Supervisor.start_link((for f <- 1..n, do: Supervisor.child_spec({Fam, {f, me}}, id: f)), strategy: :one_for_one)
wait.(wait, 4 * n)
for r <- 1..5 do
  Process.sleep(6000)
  t = System.monotonic_time(:nanosecond)
  for f <- 1..n do [{_, p}] = :ets.lookup(:second, f); GenServer.cast(p, {:bust, 1000}) end
  wait.(wait, 4 * n)
  IO.puts("  #{r}: #{n} families restarted in #{Float.round((System.monotonic_time(:nanosecond) - t) / 1.0e6, 1)}ms")
end
