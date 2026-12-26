defmodule ElixirDrops.NewsletterTest do
  use ElixirDrops.DataCase, async: true

  import Swoosh.TestAssertions

  alias ElixirDrops.Newsletter
  alias ElixirDrops.Newsletter.NewsletterSubscriber
  alias ElixirDrops.Newsletter.RateLimiter
  alias ElixirDrops.Repo

  @confirm_subject "Confirm your ElixirDrops weekly digest"
  @confirm_prefix "Click the link below to confirm your weekly ElixirDrops digest subscription: "
  @sender {"ElixirDrops", "drops@elixirdrops.net"}

  defp unique_email(prefix) do
    "#{prefix}-#{System.unique_integer([:positive])}@example.com"
  end

  defp confirm_url(token), do: "https://elixirdrops.net/subscribe/confirm/#{token}"

  defp start_limiter(opts \\ []) do
    start_supervised!({RateLimiter, Keyword.put(opts, :name, nil)})
  end

  describe "subscribe/4" do
    test "creates a pending subscriber, sends one confirmation email, and enforces per-address hourly limit" do
      limiter = start_limiter()
      email = unique_email("pending")
      now = ~U[2026-12-26 10:00:00.000000Z]

      assert {:ok, :accepted} =
               Newsletter.subscribe("  #{String.upcase(email)} ", {10, 0, 0, 1}, &confirm_url/1,
                 now: now,
                 rate_limiter: limiter
               )

      subscriber = Repo.get_by!(NewsletterSubscriber, email: email)
      assert subscriber.status == "pending"
      assert is_binary(subscriber.confirm_token)
      assert is_binary(subscriber.unsubscribe_token)
      assert DateTime.diff(subscriber.confirm_token_expires_at, now, :second) == 7 * 86_400

      expected_body = @confirm_prefix <> confirm_url(subscriber.confirm_token)

      assert_email_sent(
        from: @sender,
        subject: @confirm_subject,
        text_body: expected_body,
        to: [{"", email}]
      )

      within_hour = DateTime.add(now, 3_599, :second)

      assert {:ok, :accepted} =
               Newsletter.subscribe(email, {10, 0, 0, 2}, &confirm_url/1,
                 now: within_hour,
                 rate_limiter: limiter
               )

      refute_email_sent()

      after_hour = DateTime.add(now, 3_600, :second)

      assert {:ok, :accepted} =
               Newsletter.subscribe(email, {10, 0, 0, 3}, &confirm_url/1,
                 now: after_hour,
                 rate_limiter: limiter
               )

      refreshed = Repo.get_by!(NewsletterSubscriber, email: email)
      assert refreshed.confirm_token != subscriber.confirm_token
      assert_email_sent(subject: @confirm_subject, to: [{"", email}])
    end

    test "keeps active subscribers active with zero emails and allows unsubscribed addresses to re-subscribe" do
      limiter = start_limiter()
      email = unique_email("lifecycle")
      start_time = ~U[2026-12-26 10:00:00.000000Z]

      assert {:ok, :accepted} =
               Newsletter.subscribe(email, {10, 0, 1, 1}, &confirm_url/1,
                 now: start_time,
                 rate_limiter: limiter
               )

      assert_email_sent(subject: @confirm_subject, to: [{"", email}])

      pending = Repo.get_by!(NewsletterSubscriber, email: email)

      assert {:ok, active} =
               Newsletter.confirm_subscription(pending.confirm_token, now: start_time)

      assert active.status == "active"

      two_hours_later = DateTime.add(start_time, 7_200, :second)

      assert {:ok, :accepted} =
               Newsletter.subscribe(email, {10, 0, 1, 2}, &confirm_url/1,
                 now: two_hours_later,
                 rate_limiter: limiter
               )

      refute_email_sent()
      assert Repo.get_by!(NewsletterSubscriber, email: email).status == "active"

      assert {:ok, unsubscribed} =
               Newsletter.unsubscribe(active.unsubscribe_token, now: two_hours_later)

      assert unsubscribed.status == "unsubscribed"
      assert is_nil(unsubscribed.confirm_token)
      assert is_nil(unsubscribed.unsubscribe_token)

      assert {:ok, :accepted} =
               Newsletter.subscribe(email, {10, 0, 1, 3}, &confirm_url/1,
                 now: two_hours_later,
                 rate_limiter: limiter
               )

      resubscribed = Repo.get_by!(NewsletterSubscriber, email: email)
      assert resubscribed.status == "pending"
      assert resubscribed.confirm_token != pending.confirm_token
      assert is_binary(resubscribed.unsubscribe_token)
      assert_email_sent(subject: @confirm_subject, to: [{"", email}])
    end

    test "rejects invalid emails without persisting and enforces 10 accepted requests per IP per hour" do
      limiter = start_limiter()

      assert {:error, %Ecto.Changeset{}} =
               Newsletter.subscribe("bad-email", {10, 0, 2, 1}, &confirm_url/1,
                 rate_limiter: limiter
               )

      assert is_nil(Repo.get_by(NewsletterSubscriber, email: "bad-email"))
      refute_email_sent()

      ip = {10, 0, 2, 99}

      for index <- 1..10 do
        addr = unique_email("ip-#{index}")

        assert {:ok, :accepted} =
                 Newsletter.subscribe(addr, ip, &confirm_url/1, rate_limiter: limiter)

        assert_email_sent(subject: @confirm_subject, to: [{"", addr}])
      end

      blocked_email = unique_email("ip-11")

      assert {:error, :rate_limited} =
               Newsletter.subscribe(blocked_email, ip, &confirm_url/1, rate_limiter: limiter)

      assert is_nil(Repo.get_by(NewsletterSubscriber, email: blocked_email))
      refute_email_sent()
    end
  end

  describe "confirm_subscription/2" do
    test "confirms pending subscribers within 7 days and rejects expired or unknown tokens" do
      limiter = start_limiter()
      email = unique_email("confirm")
      now = ~U[2026-12-26 10:00:00.000000Z]

      assert {:ok, :accepted} =
               Newsletter.subscribe(email, {10, 0, 3, 1}, &confirm_url/1,
                 now: now,
                 rate_limiter: limiter
               )

      subscriber = Repo.get_by!(NewsletterSubscriber, email: email)
      expired_time = DateTime.add(now, 7 * 86_400 + 1, :second)

      assert {:error, :invalid_token} =
               Newsletter.confirm_subscription(subscriber.confirm_token, now: expired_time)

      assert {:error, :invalid_token} = Newsletter.confirm_subscription("unknown-token", now: now)

      at_boundary = DateTime.add(now, 7 * 86_400, :second)

      assert {:ok, confirmed} =
               Newsletter.confirm_subscription(subscriber.confirm_token, now: at_boundary)

      assert confirmed.status == "active"
      assert confirmed.confirmed_at == at_boundary
      assert is_nil(confirmed.confirm_token)
    end
  end

  describe "unsubscribe/2" do
    test "clears both tokens on valid unsubscribe and rejects unknown tokens" do
      limiter = start_limiter()
      email = unique_email("unsub")

      assert {:ok, :accepted} =
               Newsletter.subscribe(email, {10, 0, 4, 1}, &confirm_url/1, rate_limiter: limiter)

      subscriber = Repo.get_by!(NewsletterSubscriber, email: email)

      assert {:ok, updated} = Newsletter.unsubscribe(subscriber.unsubscribe_token)
      assert updated.status == "unsubscribed"
      assert is_nil(updated.confirm_token)
      assert is_nil(updated.unsubscribe_token)
      refute is_nil(updated.unsubscribed_at)

      assert {:error, :invalid_token} = Newsletter.unsubscribe(subscriber.unsubscribe_token)
      assert {:error, :invalid_token} = Newsletter.unsubscribe("unknown-token")
    end
  end
end
