defmodule ElixirDrops.StructuredDataDescriptionTest do
  use ElixirDrops.DataCase, async: true

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.DropsFixtures

  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.StructuredData

  describe "generate_drop_json_ld/1" do
    @describetag error_path_exemption:
                   "This formatter accepts a drop struct and always returns encoded JSON; nil body handling is covered below."

    test "strips markdown syntax and urls from description while preserving articleBody" do
      user = user_fixture()

      body = """
      ## Heading

      Use `Enum.chunk_by/2` with [docs](https://hexdocs.pm/elixir).

      ![img](https://example.com/a.png)

      ```elixir
      Enum.chunk_by([1], & &1)
      ```
      """

      drop = drop_fixture(%Drop{}, user, %{title: "Chunking lists", body: String.trim(body)})

      decoded =
        drop
        |> StructuredData.generate_drop_json_ld()
        |> Jason.decode!()

      assert decoded["description"] == "Heading Use Enum.chunk_by/2 with docs."
      assert decoded["articleBody"] == drop.body
    end

    test "escapes script tags and bounds description to 160 characters" do
      user = user_fixture()

      repeated =
        "Practical Elixir tips with `Enum.map/2` and [guides](https://hexdocs.pm/elixir). "

      body =
        "## Intro\n\n</script><script>alert('xss')</script> javascript:void(0) " <>
          String.duplicate(repeated, 4)

      drop = drop_fixture(%Drop{}, user, %{title: "Safety", body: body})

      decoded =
        drop
        |> StructuredData.generate_drop_json_ld()
        |> Jason.decode!()

      description = decoded["description"]

      assert String.length(description) <= 160
      assert String.length(description) > 0
      refute description =~ "##"
      refute description =~ "`"
      refute description =~ ~r/<\/script>/i
      refute description =~ ~r/<script/i
      refute description =~ ~r/javascript:/i
      refute description =~ ~r/vbscript:/i
      refute description =~ ~r/data:/i
    end

    test "returns empty description when body is nil" do
      user = user_fixture()
      drop = %{drop_fixture(%Drop{}, user) | body: nil}

      decoded =
        drop
        |> StructuredData.generate_drop_json_ld()
        |> Jason.decode!()

      assert decoded["description"] == ""
      assert decoded["articleBody"] == ""
    end
  end
end
