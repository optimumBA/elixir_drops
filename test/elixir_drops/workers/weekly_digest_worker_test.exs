defmodule ElixirDrops.Workers.WeeklyDigestWorkerTest do
  # Mutates application config (:newsletter_enabled) in disabled-mode tests.
  use ElixirDrops.DataCase, async: false

  import ElixirDrops.AccountsFixtures
  import ElixirDrops.DropsFixtures
  import Swoosh.TestAssertions

  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Newsletter.NewsletterSubscriber
  alias ElixirDrops.Repo
  alias ElixirDrops.Workers.WeeklyDigestWorker

  @digest_intro "Here are the ElixirDrops published in the past 7 days:"
  @digest_subject "ElixirDrops weekly digest"
  @sender {"ElixirDrops", "drops@elixirdrops.net"}

  defp unique_email(prefix) do
    "#{prefix}-#{System.unique_integer([:positive])}@example.com"
  end

  defp insert_subscriber!(email, status, unsubscribe_token) do
    now = DateTime.utc_now()

    %NewsletterSubscriber{}
    |> NewsletterSubscriber.changeset(%{
      confirmed_at: if(status == "active", do: now, else: nil),
      email: email,
      status: status,
      unsubscribe_token: unsubscribe_token
    })
    |> Repo.insert!()
  end

  defp drain_emails do
    receive do
      {:email, email} -> [email | drain_emails()]
    after
      0 -> []
    end
  end

  describe "perform/1" do
    test "is scheduled via Oban.Plugins.Cron for Mondays at 09:00 UTC in config/config.exs" do
      config = Config.Reader.read!("config/config.exs", env: :prod)
      oban_config = get_in(config, [:elixir_drops, Oban]) || []
      plugins = Keyword.get(oban_config, :plugins, [])

      assert {Oban.Plugins.Cron, cron_opts} =
               Enum.find(plugins, fn
                 {Oban.Plugins.Cron, opts} when is_list(opts) -> true
                 _other -> false
               end)

      assert Keyword.get(cron_opts, :timezone, "Etc/UTC") in ["Etc/UTC", "UTC"]

      crontab = Keyword.get(cron_opts, :crontab, [])

      assert Enum.any?(crontab, fn
               {"0 9 * * 1", WeeklyDigestWorker} -> true
               {"0 9 * * 1", WeeklyDigestWorker, _opts} -> true
               _other -> false
             end)
    end

    test "sends isolated emails with recent drops and unsubscribe headers only to active subscribers" do
      user = user_fixture()

      recent_seed =
        drop_fixture(%Drop{}, user, %{title: "Recent Digest Drop", body: "Recent body"})

      recent_drop = update_drop_inserted_at(recent_seed, -86_400)

      old_seed = drop_fixture(%Drop{}, user, %{title: "Old Digest Drop", body: "Old body"})
      old_drop = update_drop_inserted_at(old_seed, -10 * 86_400)

      active_one = insert_subscriber!(unique_email("active-one"), "active", "unsub-active-one")
      active_two = insert_subscriber!(unique_email("active-two"), "active", "unsub-active-two")
      _pending = insert_subscriber!(unique_email("pending"), "pending", "unsub-pending")
      _unsubscribed = insert_subscriber!(unique_email("unsubscribed"), "unsubscribed", nil)

      assert :ok = perform_job(WeeklyDigestWorker, %{})

      emails = drain_emails()
      assert length(emails) == 2

      email_one = Enum.find(emails, fn email -> email.to == [{"", active_one.email}] end)
      email_two = Enum.find(emails, fn email -> email.to == [{"", active_two.email}] end)

      refute is_nil(email_one)
      refute is_nil(email_two)

      assert email_one.from == @sender
      assert email_one.cc == []
      assert email_one.bcc == []
      assert email_one.subject == @digest_subject
      assert email_one.text_body =~ @digest_intro
      assert email_one.text_body =~ recent_drop.title
      assert email_one.text_body =~ "/d/#{recent_drop.short_id}/#{recent_drop.slug}\n"
      refute email_one.text_body =~ old_drop.title
      assert email_one.text_body =~ "Unsubscribe: "
      assert email_one.text_body =~ "/unsubscribe/#{active_one.unsubscribe_token}"
      refute email_one.text_body =~ active_two.email
      refute email_one.text_body =~ active_two.unsubscribe_token

      assert email_one.headers["List-Unsubscribe"] =~
               "/unsubscribe/#{active_one.unsubscribe_token}"

      refute email_one.headers["List-Unsubscribe"] =~ active_two.unsubscribe_token

      assert email_two.from == @sender
      assert email_two.cc == []
      assert email_two.bcc == []
      assert email_two.subject == @digest_subject
      assert email_two.text_body =~ "/unsubscribe/#{active_two.unsubscribe_token}"
      refute email_two.text_body =~ active_one.email
      refute email_two.text_body =~ active_one.unsubscribe_token

      assert email_two.headers["List-Unsubscribe"] =~
               "/unsubscribe/#{active_two.unsubscribe_token}"
    end

    test "guarantees per-week idempotency across retries and delivers to newly added active subscribers" do
      user = user_fixture()
      drop = drop_fixture(%Drop{}, user, %{title: "Idempotent Drop", body: "Body"})
      update_drop_inserted_at(drop, -3_600)

      first_subscriber = insert_subscriber!(unique_email("first"), "active", "unsub-first")

      assert :ok = perform_job(WeeklyDigestWorker, %{})
      assert_email_sent(subject: @digest_subject, to: [{"", first_subscriber.email}])

      assert :ok = perform_job(WeeklyDigestWorker, %{})
      refute_email_sent()

      second_subscriber = insert_subscriber!(unique_email("second"), "active", "unsub-second")

      assert :ok = perform_job(WeeklyDigestWorker, %{})
      assert_email_sent(subject: @digest_subject, to: [{"", second_subscriber.email}])
      refute_email_sent()

      assert :ok = perform_job(WeeklyDigestWorker, %{})
      refute_email_sent()
    end

    test "sends zero emails and returns ok when no drops exist in the past 7 days" do
      user = user_fixture()
      old_drop = drop_fixture(%Drop{}, user, %{title: "Older Than Seven Days", body: "Old body"})
      update_drop_inserted_at(old_drop, -8 * 86_400)

      _subscriber = insert_subscriber!(unique_email("empty-week"), "active", "unsub-empty-week")

      assert :ok = perform_job(WeeklyDigestWorker, %{})
      refute_email_sent()
    end

    test "sends zero emails and returns ok when newsletter sending is disabled" do
      previous = Application.fetch_env(:elixir_drops, :newsletter_enabled)
      Application.put_env(:elixir_drops, :newsletter_enabled, false)

      on_exit(fn ->
        case previous do
          {:ok, value} -> Application.put_env(:elixir_drops, :newsletter_enabled, value)
          :error -> Application.delete_env(:elixir_drops, :newsletter_enabled)
        end
      end)

      user = user_fixture()
      drop = drop_fixture(%Drop{}, user, %{title: "Disabled Mode Drop", body: "Body"})
      update_drop_inserted_at(drop, -3_600)

      _subscriber = insert_subscriber!(unique_email("disabled"), "active", "unsub-disabled")

      assert :ok = perform_job(WeeklyDigestWorker, %{})
      refute_email_sent()
    end
  end
end
