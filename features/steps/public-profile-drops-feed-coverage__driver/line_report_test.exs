# Acceptance helper: prints the per-line call counts of the public profile Drops
# feed modules from the :cover data of this `mix test --cover` run, once every
# test has finished. The acceptance step reads the PPDFC lines from the output.
feed_modules = [
  ElixirDrops.Drops,
  ElixirDropsWeb.DropsListHelper,
  ElixirDropsWeb.ProfileLive.Show
]

ExUnit.after_suite(fn _results ->
  Enum.each(feed_modules, fn module ->
    with {:file, _path} <- :cover.is_compiled(module),
         {:ok, lines} <- :cover.analyse(module, :calls, :line) do
      for {{_module, line}, calls} <- lines, line > 0 do
        IO.puts("PPDFC #{inspect(module)} #{line} #{calls}")
      end
    end
  end)
end)

defmodule PublicProfileDropsFeedCoverageLineReportTest do
  use ExUnit.Case, async: true

  @feed_modules [
    ElixirDrops.Drops,
    ElixirDropsWeb.DropsListHelper,
    ElixirDropsWeb.ProfileLive.Show
  ]

  test "the feed modules are compiled for coverage in this run" do
    for module <- @feed_modules do
      assert match?({:file, _path}, :cover.is_compiled(module))
    end
  end
end
