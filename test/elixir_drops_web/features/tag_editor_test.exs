defmodule ElixirDropsWeb.Features.TagEditorTest do
  @moduledoc """
  Browser regression test for the tags field of the Drop editor.

  Run with `FEATURE_TESTS=true mix test --include feature`.
  """

  use ElixirDropsWeb.FeatureCase, async: true

  @moduletag :feature

  describe "tags field" do
    test "keeps the text not yet entered while the author writes the body", %{conn: conn} do
      user = user_fixture(%{github_username: "tagtyper"})

      conn
      |> sign_in_user(user)
      |> visit(~p"/drops/new")
      |> assert_has("[data-phx-main].phx-connected")
      |> type("#drop-tags-input", "c++")
      |> type("#drop-editor-input", "Plain words.")
      |> assert_has("#drop-preview", text: "Plain words.")
      |> click_button("Create Drop")
      |> assert_has("#drop-tags-errors", text: "c++ may only use")
    end
  end
end
