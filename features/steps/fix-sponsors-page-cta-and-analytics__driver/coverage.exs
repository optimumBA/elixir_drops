# Runs the controller tests named in SPONSORS_TESTS once on the real page and
# once for each way SPONSORS_BREAKS breaks the served /sponsors page, so the step
# file can tell which broken points the tests notice. No file is written.
defmodule FixSponsorsPageCtaAndAnalytics.Break do
  @spec register(Plug.Conn.t()) :: Plug.Conn.t()
  def register(%{path_info: ["sponsors"]} = conn),
    do: Plug.Conn.register_before_send(conn, &break/1)

  def register(conn), do: conn

  defp break(conn) do
    body = IO.iodata_to_binary(conn.resp_body)
    pairs = Enum.map(:persistent_term.get(__MODULE__), fn [from, to] -> {pattern(from), to} end)

    if Enum.all?(pairs, fn {from, _to} -> body =~ from end),
      do: :persistent_term.put({__MODULE__, :applied}, true)

    broken =
      Enum.reduce(pairs, body, fn {from, to}, acc -> Regex.replace(from, acc, fn _ -> to end) end)

    %{conn | resp_body: broken}
  end

  # Any run of white space in the page matches a space of the text to break.
  defp pattern(text),
    do: text |> String.split() |> Enum.map_join("\\s+", &Regex.escape/1) |> Regex.compile!()
end

alias FixSponsorsPageCtaAndAnalytics.Break

Code.put_compiler_option(:ignore_module_conflict, true)

# The endpoint is recompiled in memory with one extra plug in front.
endpoint = "lib/elixir_drops_web/endpoint.ex"
source = File.read!(endpoint)
use_line = "use Phoenix.Endpoint, otp_app: :elixir_drops"

with_break =
  String.replace(source, use_line, """
  #{use_line}

    plug :break_sponsors_page
    defp break_sponsors_page(conn, _opts), do: #{inspect(Break)}.register(conn)
  """)

true = with_break != source
Code.compile_string(with_break, endpoint)

Code.require_file("test/test_helper.exs")
ExUnit.configure(autorun: false)

tests = System.fetch_env!("SPONSORS_TESTS")
breaks = "SPONSORS_BREAKS" |> System.fetch_env!() |> Jason.decode!()

rows =
  for {point, pairs} <- [{"nothing", []} | Map.to_list(breaks)] do
    :persistent_term.put(Break, pairs)
    :persistent_term.put({Break, :applied}, false)
    Code.unrequire_files([Path.expand(tests)])
    Code.require_file(tests)
    result = ExUnit.run()

    %{
      point: point,
      ran: result.total - result.excluded - result.skipped,
      failures: result.failures,
      applied: :persistent_term.get({Break, :applied})
    }
  end

IO.puts("SPONSORS_COVERAGE " <> Jason.encode!(rows))
