defmodule ElixirDrops.SitemapBootWorkerTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias ElixirDrops.SitemapBootWorker

  describe "child_spec/1" do
    test "uses temporary restart strategy" do
      spec = SitemapBootWorker.child_spec([])
      assert spec.restart == :temporary
    end
  end

  describe "start_link/1" do
    test "returns ignore without running the generator when disabled" do
      parent = self()

      assert :ignore =
               SitemapBootWorker.start_link(
                 enabled: false,
                 generator: fn ->
                   send(parent, :ran)
                   {:ok, "sitemap.xml"}
                 end
               )

      refute_receive :ran
    end

    test "returns immediately without blocking on generator work" do
      parent = self()

      generator = fn ->
        send(parent, {:started, self()})

        receive do
          :continue -> {:ok, "sitemap.xml"}
        end
      end

      pid = start_supervised!({SitemapBootWorker, generator: generator})
      ref = Process.monitor(pid)

      assert_receive {:started, ^pid}
      send(pid, :continue)
      assert_receive {:DOWN, ^ref, :process, ^pid, :normal}
    end

    test "exits normally when generator returns an error" do
      log =
        capture_log(fn ->
          pid = start_supervised!({SitemapBootWorker, generator: fn -> {:error, "db busy"} end})
          ref = Process.monitor(pid)
          assert_receive {:DOWN, ^ref, :process, ^pid, :normal}
        end)

      assert log =~ "Boot sitemap generation failed: \"db busy\""
    end
  end

  describe "regenerate/1" do
    test "returns ok when generator succeeds" do
      assert :ok = SitemapBootWorker.regenerate(fn -> {:ok, "sitemap.xml"} end)
    end

    test "logs warning and returns ok when generator returns an error" do
      log =
        capture_log(fn ->
          assert :ok = SitemapBootWorker.regenerate(fn -> {:error, "unavailable"} end)
        end)

      assert log =~ "Boot sitemap generation failed: \"unavailable\""
    end

    test "logs warning and returns ok when generator raises" do
      log =
        capture_log(fn ->
          assert :ok =
                   SitemapBootWorker.regenerate(fn ->
                     raise DBConnection.ConnectionError, message: "connection refused"
                   end)
        end)

      assert log =~ "Boot sitemap generation raised: connection refused"
    end

    test "logs warning and returns ok when generator exits" do
      log =
        capture_log(fn ->
          assert :ok = SitemapBootWorker.regenerate(fn -> exit(:noproc) end)
        end)

      assert log =~ "Boot sitemap generation exited: :noproc"
    end
  end
end
