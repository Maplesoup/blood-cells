# The workloads of crunch.blood on BEAM. NIF=/path/without/.so elixir crunch.exs
defmodule N do
  @on_load :l
  def l, do: :erlang.load_nif(String.to_charlist(System.get_env("NIF")), 0)
  def add(_, _), do: :erlang.nif_error(:x)
  def sum_list(_), do: :erlang.nif_error(:x)
  def scale_list(_), do: :erlang.nif_error(:x)
  def sum_bin(_), do: :erlang.nif_error(:x)
  def scale_bin(_), do: :erlang.nif_error(:x)
end
defmodule C do
  import Bitwise
  def mandel(n, max), do: rows(0, n, max, 0)
  defp rows(n, n, _, t), do: t
  defp rows(py, n, max, t), do: rows(py + 1, n, max, cols(0, n, py / n * 2.0 - 1.0, max, t))
  defp cols(n, n, _, _, t), do: t
  defp cols(px, n, ci, max, t), do: cols(px + 1, n, ci, max, t + it(0.0, 0.0, px / n * 3.0 - 2.0, ci, 0, max))
  defp it(_, _, _, _, max, max), do: max
  defp it(x, y, cr, ci, k, max) when is_float(x) and is_float(y) and is_float(cr) and is_float(ci) do
    if x * x + y * y <= 4.0, do: it(x * x - y * y + cr, 2.0 * x * y + ci, cr, ci, k + 1, max), else: k
  end
  def matmul(n) do
    a = for i <- 0..(n - 1), do: for(k <- 0..(n - 1), do: rem(i * n + k, 7) + 0.5)
    bt = for j <- 0..(n - 1), do: for(k <- 0..(n - 1), do: rem(k * n + j, 5) + 0.25)
    c = for r <- a, do: for(q <- bt, do: dot(r, q, 0.0))
    Enum.reduce(c, 0.0, fn r, s -> s + sum(r, 0.0) end)
  end
  defp dot([x | xs], [y | ys], s) when is_float(x) and is_float(y) and is_float(s), do: dot(xs, ys, s + x * y)
  defp dot([], [], s), do: s
  def sum([x | xs], s) when is_float(x) and is_float(s), do: sum(xs, s + x)
  def sum([], s), do: s
  # :atomics is BEAM's in-place array.
  def sieve(n), do: sv(2, n, :atomics.new(n + 1, signed: false), 0)
  defp sv(i, n, _, c) when i > n, do: c
  defp sv(i, n, m, c) do
    if :atomics.get(m, i) == 0 do cross(i * i, i, n, m); sv(i + 1, n, m, c + 1) else sv(i + 1, n, m, c) end
  end
  defp cross(j, _, n, _) when j > n, do: :ok
  defp cross(j, i, n, m) do :atomics.put(m, j, 1); cross(j + i, i, n, m) end
  def mix(0, x), do: x
  def mix(k, x) when x >= 0 and x < 0x800000000000000 do
    x = bxor(x, (x &&& 0x3FFFFFFFFFFF) <<< 13); x = bxor(x, x >>> 7); x = bxor(x, (x &&& 0x3FFFFFFFFFF) <<< 17); mix(k - 1, x)
  end
  def calls(n, n, a), do: a
  def calls(i, n, a), do: calls(i + 1, n, N.add(a, i))
  def last(b) do <<x::float-native>> = :binary.part(b, byte_size(b), -8); x end
end
xs = for i <- 0..999_999, do: rem(i, 1000) + 0.5
bin = for x <- xs, into: <<>>, do: <<x::float-native>>
xs2 = N.scale_list(xs)
for {name, f} <- [{"mandelbrot 400x400", fn -> C.mandel(400, 200) end}, {"matrix multiply 256", fn -> C.matmul(256) end}, {"primes to 2M (:atomics)", fn -> C.sieve(2_000_000) end},
  {"integer mixing 20M", fn -> C.mix(20_000_000, 0x9E3779B9) |> rem(1_000_003) end}, {"10M tiny NIF calls", fn -> C.calls(0, 10_000_000, 0) end},
  {"NIF sums 1M floats, list", fn -> N.sum_list(xs) end}, {"NIF sums 1M floats, binary", fn -> N.sum_bin(bin) end},
  {"NIF scales 1M floats, list", fn -> N.scale_list(xs) end}, {"NIF scales 1M floats, binary", fn -> N.scale_bin(bin) end}, {"own loop sums 1M floats", fn -> C.sum(xs2, 0.0) end}] do
  rs = for _ <- 1..7 do :erlang.garbage_collect(); t = System.monotonic_time(:nanosecond); r = f.(); {System.monotonic_time(:nanosecond) - t, r} end
  {_, r} = hd(rs); r = cond do is_list(r) -> List.last(r); is_binary(r) -> C.last(r); true -> r end
  IO.puts(String.pad_trailing(name, 30) <> "#{Float.round((rs |> Enum.map(&elem(&1, 0)) |> Enum.sort() |> Enum.at(3)) / 1.0e6, 3)}ms answer=#{r}")
end
