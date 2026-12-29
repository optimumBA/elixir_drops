defmodule ElixirDrops.ApplicationTest do
  use ExUnit.Case, async: true

  alias ElixirDrops.SitemapBootWorker

  describe "child_specs/0" do
    test "includes the boot sitemap worker on the parent node" do
      assert Enum.any?(ElixirDrops.Application.child_specs(), fn
               {SitemapBootWorker, _opts} -> true
               _other -> false
             end)
    end
  end
end
