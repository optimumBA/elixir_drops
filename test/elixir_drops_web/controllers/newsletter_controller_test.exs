defmodule ElixirDropsWeb.NewsletterControllerTest do
  # Mutates application config (:newsletter_enabled) in disabled-mode tests.
  use ElixirDropsWeb.ConnCase, async: false

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.DropsFixtures
  import ExUnit.CaptureIO
  import Swoosh.TestAssertions

  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Newsletter.NewsletterSubscriber
  alias ElixirDrops.Newsletter.RateLimiter
  alias ElixirDrops.Repo

  @confirm_button "Confirm subscription"
  @confirm_success "Your ElixirDrops weekly digest subscription is confirmed."
  @invalid_token_message "This link is invalid or has expired."
  @subscribe_response "If that email can be subscribed, check your inbox for a confirmation link."
  @unsubscribe_button "Unsubscribe"
  @unsubscribe_success "You have been unsubscribed from the ElixirDrops weekly digest."

  setup do
    RateLimiter.reset()
    :ok
  end

  defp unique_email(prefix) do
    "#{prefix}-#{System.unique_integer([:positive])}@example.com"
  end

  describe "POST /subscribe" do
    test "enforces CSRF protection" do
      assert_raise Plug.CSRFProtection.InvalidCSRFTokenError, fn ->
        build_conn()
        |> put_private(:plug_skip_csrf_protection, false)
        |> post(~p"/subscribe", %{"email" => unique_email("csrf")})
      end
    end

    test "returns uniform response for valid emails and 422 for invalid emails", %{conn: conn} do
      email = unique_email("uniform")

      conn_new = post(conn, ~p"/subscribe", %{"email" => email})
      assert html_response(conn_new, 200) =~ @subscribe_response
      assert_email_sent(to: [{"", email}])

      conn_pending = post(build_conn(), ~p"/subscribe", %{"email" => email})
      assert html_response(conn_pending, 200) =~ @subscribe_response
      refute_email_sent()

      conn_invalid = post(build_conn(), ~p"/subscribe", %{"email" => "invalid-email"})
      body = html_response(conn_invalid, 422)
      refute body =~ @subscribe_response
      refute_email_sent()
    end

    test "returns 404 and hides subscribe forms when newsletter is disabled" do
      previous = Application.fetch_env(:elixir_drops, :newsletter_enabled)
      Application.put_env(:elixir_drops, :newsletter_enabled, false)

      on_exit(fn ->
        case previous do
          {:ok, value} -> Application.put_env(:elixir_drops, :newsletter_enabled, value)
          :error -> Application.delete_env(:elixir_drops, :newsletter_enabled)
        end
      end)

      user = user_fixture()
      drop = drop_fixture(%Drop{}, user)

      archive_html =
        build_conn()
        |> get(~p"/archive")
        |> html_response(200)

      refute archive_html =~ ~s(action="/subscribe")

      drop_html =
        build_conn()
        |> get(~p"/d/#{drop.short_id}/#{drop.slug}")
        |> html_response(200)

      refute drop_html =~ ~s(action="/subscribe")

      conn = post(build_conn(), ~p"/subscribe", %{"email" => unique_email("disabled")})
      body = html_response(conn, 404)
      not_found_page = Floki.parse_document!(body)
      assert [_header] = Floki.find(not_found_page, "header")
      assert [_app_script] = Floki.find(not_found_page, ~s(script[src*="/assets/js/app"]))
      refute_email_sent()
    end
  end

  describe "/subscribe/confirm/:token" do
    test "keeps GET read-only, mutates only on POST, and returns 404 for unknown or expired tokens" do
      email = unique_email("routes")
      post(build_conn(), ~p"/subscribe", %{"email" => email})

      subscriber = Repo.get_by!(NewsletterSubscriber, email: email)

      get_confirm = get(build_conn(), ~p"/subscribe/confirm/#{subscriber.confirm_token}")
      confirm_page = html_response(get_confirm, 200)
      assert confirm_page =~ @confirm_button
      assert Repo.get_by!(NewsletterSubscriber, email: email).status == "pending"

      post_confirm = post(build_conn(), ~p"/subscribe/confirm/#{subscriber.confirm_token}")
      assert html_response(post_confirm, 200) =~ @confirm_success
      assert Repo.get_by!(NewsletterSubscriber, email: email).status == "active"

      reconfirm = post(build_conn(), ~p"/subscribe/confirm/#{subscriber.confirm_token}")
      assert html_response(reconfirm, 404) =~ @invalid_token_message

      get_unsub = get(build_conn(), ~p"/unsubscribe/#{subscriber.unsubscribe_token}")
      unsub_page = html_response(get_unsub, 200)
      assert unsub_page =~ @unsubscribe_button
      assert Repo.get_by!(NewsletterSubscriber, email: email).status == "active"

      post_unsub = post(build_conn(), ~p"/unsubscribe/#{subscriber.unsubscribe_token}")
      assert html_response(post_unsub, 200) =~ @unsubscribe_success

      after_unsub = Repo.get_by!(NewsletterSubscriber, email: email)
      assert after_unsub.status == "unsubscribed"
      assert is_nil(after_unsub.confirm_token)
      assert is_nil(after_unsub.unsubscribe_token)

      unknown_confirm = get(build_conn(), ~p"/subscribe/confirm/unknown-token")
      assert html_response(unknown_confirm, 404) =~ @invalid_token_message

      unknown_unsub = post(build_conn(), ~p"/unsubscribe/unknown-token")
      assert html_response(unknown_unsub, 404) =~ @invalid_token_message
    end
  end

  describe "/privacy" do
    test "returns 404 and sanitization deletes all newsletter_subscribers rows" do
      assert html_response(get(build_conn(), "/privacy"), 404)

      _user = user_fixture()
      email = unique_email("sanitize")
      post(build_conn(), ~p"/subscribe", %{"email" => email})
      assert Repo.aggregate(NewsletterSubscriber, :count, :id) > 0

      capture_io(fn ->
        Code.eval_file("priv/repo/sanitize_prod_data.exs")
      end)

      assert Repo.aggregate(NewsletterSubscriber, :count, :id) == 0
    end
  end
end
