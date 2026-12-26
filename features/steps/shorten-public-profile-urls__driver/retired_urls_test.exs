defmodule ShortenPublicProfileUrls.RetiredUrlsTest do
  use ElixirDropsWeb.ConnCase, async: true

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.DropsFixtures

  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Drops.ShortIdGenerator

  defp http_get(conn, path) do
    result = get(conn, path)
    {result.status, result.resp_headers, result.resp_body}
  rescue
    exception ->
      {Plug.Exception.status(exception), [], Exception.message(exception)}
  end

  defp assert_404_no_redirect!(conn, path) do
    {status, headers, _body} = http_get(conn, path)
    location = List.keyfind(headers, "location", 0)

    assert status == 404,
           "expected HTTP 404 for GET #{path}, got status #{inspect(status)} (location: #{inspect(location)})"

    assert is_nil(location),
           "expected no redirect header for GET #{path}, got location #{inspect(location)}"
  end

  test "retired UUID profile URLs and unknown short IDs return 404 without redirecting while Drop short URLs resolve",
       %{conn: conn} do
    user = user_fixture(%{name: "Retired UUID Author", github_username: "retired_uuid_author"})
    drop = drop_fixture(%Drop{}, user, %{title: "Still Resolving Drop"})

    # Former UUID profile URL and both UUID tab URLs must return 404 without redirecting.
    assert_404_no_redirect!(conn, "/u/#{user.id}")
    assert_404_no_redirect!(conn, "/u/#{user.id}/drops")
    assert_404_no_redirect!(conn, "/u/#{user.id}/comments")

    # Unknown short ID also returns 404 without redirecting.
    unknown_short_id = ShortIdGenerator.generate()
    assert_404_no_redirect!(conn, "/u/#{unknown_short_id}")
    assert_404_no_redirect!(conn, "/u/#{unknown_short_id}/drops")
    assert_404_no_redirect!(conn, "/u/#{unknown_short_id}/comments")

    # Existing /d/<short-id> Drop URL still resolves with HTTP 200 to its Drop.
    {drop_status, _headers, drop_body} = http_get(conn, "/d/#{drop.short_id}/#{drop.slug}")
    assert drop_status == 200, "expected /d/#{drop.short_id} to return 200, got #{drop_status}"
    assert drop_body =~ "Still Resolving Drop"
  end
end
