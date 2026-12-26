defmodule WeeklyDigestAcceptanceDriver do
  import Ecto.Query

  alias ElixirDrops.AccountsFixtures
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.DropsFixtures
  alias ElixirDrops.Repo

  @migrations_dir Path.join(["priv", "repo", "migrations"])
  @newsletter_subscribers_version 20_261_226_084_533
  @sender {"ElixirDrops", "drops@elixirdrops.net"}
  @digest_subject "ElixirDrops weekly digest"
  @digest_intro "Here are the ElixirDrops published in the past 7 days:"
  @worker ElixirDrops.Workers.WeeklyDigestWorker

  def run([mode]) do
    case mode do
      "cron" ->
        check_cron()

      "delivery" ->
        ensure_migrated!()
        check_delivery()

      "idempotency" ->
        ensure_migrated!()
        check_idempotency()

      "empty_and_disabled" ->
        ensure_migrated!()
        check_empty_and_disabled()

      other ->
        fail("Unknown mode: #{other}")
    end
  end

  defp ensure_migrated! do
    Ecto.Migrator.run(Repo, @migrations_dir, :up, all: true, log: false)
  end

  defp check_cron do
    cfg = Config.Reader.read!("config/config.exs", env: :prod)
    oban_cfg = get_in(cfg, [:elixir_drops, Oban]) || []
    plugins = Keyword.get(oban_cfg, :plugins, [])

    cron_entry =
      Enum.find(plugins, fn
        {Oban.Plugins.Cron, opts} when is_list(opts) -> true
        _ -> false
      end)

    assert(
      cron_entry != nil,
      "Expected Oban.Plugins.Cron in config/config.exs Oban plugins, got: #{inspect(plugins)}"
    )

    {Oban.Plugins.Cron, cron_opts} = cron_entry
    crontab = Keyword.get(cron_opts, :crontab, [])

    has_digest_schedule =
      Enum.any?(crontab, fn
        {"0 9 * * 1", @worker} -> true
        {"0 9 * * 1", @worker, _opts} -> true
        _ -> false
      end)

    assert(
      has_digest_schedule,
      "Expected crontab entry {\"0 9 * * 1\", #{inspect(@worker)}} in Oban.Plugins.Cron, got: #{inspect(crontab)}"
    )

    timezone = Keyword.get(cron_opts, :timezone, "Etc/UTC")

    assert(
      timezone in ["Etc/UTC", "UTC"],
      "Expected UTC timezone for Oban.Plugins.Cron, got: #{inspect(timezone)}"
    )

    assert(
      Code.ensure_loaded?(@worker),
      "Expected #{inspect(@worker)} module to be compiled and loadable"
    )

    assert(
      function_exported?(@worker, :perform, 1) and function_exported?(@worker, :__opts__, 0),
      "Expected #{inspect(@worker)} to be an Oban.Worker implementing perform/1"
    )

    IO.puts("OK: cron")
  end

  defp check_delivery do
    assert_worker_loaded!()
    prev_enabled = Application.get_env(:elixir_drops, :newsletter_enabled)
    uniq = System.unique_integer([:positive])
    email_suffix = "delivery-#{uniq}@digest-test.example"
    active1_email = "active1-#{email_suffix}"
    active2_email = "active2-#{email_suffix}"
    pending_email = "pending-#{email_suffix}"
    unsub_email = "unsub-#{email_suffix}"
    tok1 = "unsub-tok-a1-#{uniq}"
    tok2 = "unsub-tok-a2-#{uniq}"
    tok_pending = "unsub-tok-p-#{uniq}"
    recent1_title = "[digest-test-#{uniq}] Recent Drop One"
    recent2_title = "[digest-test-#{uniq}] Recent Drop Two"
    old_title = "[digest-test-#{uniq}] Old Drop Ten Days"

    user = AccountsFixtures.user_fixture()

    try do
      Application.put_env(:elixir_drops, :newsletter_enabled, true)

      recent1 =
        DropsFixtures.drop_fixture(%Drop{}, user, %{title: recent1_title, body: "Recent tip one"})
        |> DropsFixtures.update_drop_inserted_at(-86_400)

      recent2 =
        DropsFixtures.drop_fixture(%Drop{}, user, %{title: recent2_title, body: "Recent tip two"})
        |> DropsFixtures.update_drop_inserted_at(-5 * 86_400)

      _old =
        DropsFixtures.drop_fixture(%Drop{}, user, %{title: old_title, body: "Old tip ten days ago"})
        |> DropsFixtures.update_drop_inserted_at(-10 * 86_400)

      insert_subscriber!(active1_email, "active", tok1)
      insert_subscriber!(active2_email, "active", tok2)
      insert_subscriber!(pending_email, "pending", tok_pending)
      insert_subscriber!(unsub_email, "unsubscribed", nil)

      drain_emails()
      result = @worker.perform(%Oban.Job{args: %{}})
      assert(result == :ok, "Expected WeeklyDigestWorker.perform/1 to return :ok, got: #{inspect(result)}")

      emails = drain_emails()

      recipients =
        emails
        |> Enum.flat_map(fn e -> Enum.map(e.to, fn {_name, addr} -> addr end) end)
        |> Enum.sort()

      assert(
        length(emails) == 2 and recipients == Enum.sort([active1_email, active2_email]),
        "Expected exactly 2 emails to active subscribers #{inspect([active1_email, active2_email])}, got #{length(emails)} emails to #{inspect(recipients)}"
      )

      verify_isolated_email!(
        find_email_for!(emails, active1_email),
        active1_email,
        tok1,
        active2_email,
        tok2,
        [recent1.title, recent2.title],
        old_title
      )

      verify_isolated_email!(
        find_email_for!(emails, active2_email),
        active2_email,
        tok2,
        active1_email,
        tok1,
        [recent1.title, recent2.title],
        old_title
      )

      IO.puts("OK: delivery")
    after
      restore_env(:newsletter_enabled, prev_enabled)
      cleanup_subscribers_like!("%-#{email_suffix}")
      cleanup_drops_for_user!(user.id)
      Repo.delete(user)
    end
  end

  defp check_idempotency do
    assert_worker_loaded!()
    prev_enabled = Application.get_env(:elixir_drops, :newsletter_enabled)
    uniq = System.unique_integer([:positive])
    email_suffix = "idem-#{uniq}@digest-test.example"
    sub1_email = "sub1-#{email_suffix}"
    sub2_email = "sub2-#{email_suffix}"
    tok1 = "unsub-idem1-#{uniq}"
    tok2 = "unsub-idem2-#{uniq}"
    user = AccountsFixtures.user_fixture()

    try do
      Application.put_env(:elixir_drops, :newsletter_enabled, true)

      DropsFixtures.drop_fixture(%Drop{}, user, %{title: "[digest-test-#{uniq}] Idem Drop", body: "Body"})
      |> DropsFixtures.update_drop_inserted_at(-3_600)

      insert_subscriber!(sub1_email, "active", tok1)

      # Run 1: sub1 receives 1 digest email
      drain_emails()
      assert(@worker.perform(%Oban.Job{args: %{}}) == :ok, "Run 1 did not return :ok")
      run1_emails = drain_emails()
      assert(length(run1_emails) == 1, "Expected 1 email on Run 1, got #{length(run1_emails)}")

      # Run 2: immediate repeat in same ISO week sends 0 emails
      assert(@worker.perform(%Oban.Job{args: %{}}) == :ok, "Run 2 did not return :ok")
      run2_emails = drain_emails()
      assert(run2_emails == [], "Expected 0 duplicate emails on Run 2, got #{length(run2_emails)}")

      # Run 3: partial/retry case — sub2 has not received this week's digest yet
      insert_subscriber!(sub2_email, "active", tok2)
      assert(@worker.perform(%Oban.Job{args: %{}}) == :ok, "Run 3 did not return :ok")
      run3_emails = drain_emails()

      run3_recipients =
        Enum.flat_map(run3_emails, fn e -> Enum.map(e.to, fn {_n, addr} -> addr end) end)

      assert(
        length(run3_emails) == 1 and run3_recipients == [sub2_email],
        "Expected 1 email only to #{sub2_email} on Run 3, got #{inspect(run3_recipients)}"
      )

      # Run 4: another repeat sends 0 emails
      assert(@worker.perform(%Oban.Job{args: %{}}) == :ok, "Run 4 did not return :ok")
      run4_emails = drain_emails()
      assert(run4_emails == [], "Expected 0 duplicate emails on Run 4, got #{length(run4_emails)}")

      # Verify deleting newsletter_subscribers succeeds with delivery state present
      cleanup_subscribers_like!("%-#{email_suffix}")

      # Verify new migration(s) after newsletter_subscribers roll back and re-migrate cleanly
      newer_migrations =
        Path.wildcard(Path.join(@migrations_dir, "*.exs"))
        |> Enum.map(fn path ->
          path
          |> Path.basename()
          |> String.split("_", parts: 2)
          |> hd()
          |> String.to_integer()
        end)
        |> Enum.filter(&(&1 > @newsletter_subscribers_version))

      assert(
        newer_migrations != [],
        "Expected a reversible migration added after #{@newsletter_subscribers_version} for weekly digest delivery state"
      )

      try do
        Ecto.Migrator.run(Repo, @migrations_dir, :down,
          to: @newsletter_subscribers_version,
          log: false
        )
      after
        Ecto.Migrator.run(Repo, @migrations_dir, :up, all: true, log: false)
      end

      IO.puts("OK: idempotency")
    after
      restore_env(:newsletter_enabled, prev_enabled)
      cleanup_subscribers_like!("%-#{email_suffix}")
      cleanup_drops_for_user!(user.id)
      Repo.delete(user)
    end
  end

  defp check_empty_and_disabled do
    assert_worker_loaded!()
    prev_enabled = Application.get_env(:elixir_drops, :newsletter_enabled)
    uniq = System.unique_integer([:positive])
    email_suffix = "empty-#{uniq}@digest-test.example"
    sub_email = "active-#{email_suffix}"
    tok = "unsub-empty-#{uniq}"
    user = AccountsFixtures.user_fixture()

    cutoff = DateTime.utc_now() |> DateTime.add(-7 * 86_400, :second) |> DateTime.to_naive()

    shifted_drops =
      from(d in Drop, where: d.inserted_at >= ^cutoff, select: {d.id, d.inserted_at})
      |> Repo.all()

    old_shift = DateTime.utc_now() |> DateTime.add(-30 * 86_400, :second) |> DateTime.to_naive() |> NaiveDateTime.truncate(:second)

    try do
      Enum.each(shifted_drops, fn {id, _ts} ->
        from(d in Drop, where: d.id == ^id)
        |> Repo.update_all(set: [inserted_at: old_shift])
      end)

      # Seed an old Drop (> 7 days) and an active subscriber
      DropsFixtures.drop_fixture(%Drop{}, user, %{title: "[digest-test-#{uniq}] Old Only", body: "Old"})
      |> DropsFixtures.update_drop_inserted_at(-10 * 86_400)

      insert_subscriber!(sub_email, "active", tok)

      # Case 1: zero Drops in past 7 days
      Application.put_env(:elixir_drops, :newsletter_enabled, true)
      drain_emails()
      res_empty = @worker.perform(%Oban.Job{args: %{}})
      assert(res_empty == :ok, "Expected :ok for empty week, got: #{inspect(res_empty)}")
      empty_emails = drain_emails()
      assert(empty_emails == [], "Expected 0 emails for empty week, got #{length(empty_emails)}")

      # Case 2: recent Drop exists, but newsletter sending is disabled
      DropsFixtures.drop_fixture(%Drop{}, user, %{title: "[digest-test-#{uniq}] Disabled Drop", body: "Body"})
      |> DropsFixtures.update_drop_inserted_at(-3_600)

      Application.put_env(:elixir_drops, :newsletter_enabled, false)
      drain_emails()
      res_disabled = @worker.perform(%Oban.Job{args: %{}})
      assert(res_disabled == :ok, "Expected :ok when disabled, got: #{inspect(res_disabled)}")
      disabled_emails = drain_emails()
      assert(disabled_emails == [], "Expected 0 emails when disabled, got #{length(disabled_emails)}")

      IO.puts("OK: empty_and_disabled")
    after
      restore_env(:newsletter_enabled, prev_enabled)
      cleanup_subscribers_like!("%-#{email_suffix}")
      cleanup_drops_for_user!(user.id)
      Repo.delete(user)

      Enum.each(shifted_drops, fn {id, orig_ts} ->
        from(d in Drop, where: d.id == ^id)
        |> Repo.update_all(set: [inserted_at: orig_ts])
      end)
    end
  end

  defp verify_isolated_email!(
         email,
         own_email,
         own_token,
         other_email,
         other_token,
         recent_titles,
         old_title
       ) do
    assert(
      email.from == @sender,
      "Expected sender #{inspect(@sender)}, got: #{inspect(email.from)}"
    )

    assert(
      length(email.to) == 1 and email.cc == [] and email.bcc == [],
      "Expected single to recipient and empty cc/bcc for #{own_email}, got to=#{inspect(email.to)} cc=#{inspect(email.cc)} bcc=#{inspect(email.bcc)}"
    )

    assert(
      email.subject == @digest_subject,
      "Expected subject #{inspect(@digest_subject)}, got: #{inspect(email.subject)}"
    )

    body = [email.text_body, email.html_body] |> Enum.reject(&is_nil/1) |> Enum.join("\n")

    assert(
      String.contains?(body, @digest_intro),
      "Expected intro copy in digest body for #{own_email}:\n#{body}"
    )

    Enum.each(recent_titles, fn title ->
      assert(
        String.contains?(body, title),
        "Expected recent drop title #{inspect(title)} in digest body for #{own_email}:\n#{body}"
      )
    end)

    assert(
      not String.contains?(body, old_title),
      "Did not expect old drop title #{inspect(old_title)} in digest body for #{own_email}"
    )

    expected_unsub_path = "/unsubscribe/#{own_token}"

    assert(
      String.contains?(body, "Unsubscribe: ") and String.contains?(body, expected_unsub_path),
      "Expected footer with Unsubscribe: <url> containing #{expected_unsub_path} for #{own_email}:\n#{body}"
    )

    assert(
      not String.contains?(body, other_email) and not String.contains?(body, other_token),
      "Digest body for #{own_email} leaked another subscriber's email or token"
    )

    list_unsub =
      Enum.find_value(email.headers || %{}, fn {k, v} ->
        if String.downcase(to_string(k)) == "list-unsubscribe", do: to_string(v)
      end)

    assert(
      is_binary(list_unsub) and String.contains?(list_unsub, expected_unsub_path) and
        not String.contains?(list_unsub, other_token),
      "Expected List-Unsubscribe header containing #{expected_unsub_path} for #{own_email}, got: #{inspect(list_unsub)}"
    )
  end

  defp find_email_for!(emails, addr) do
    Enum.find(emails, fn e ->
      Enum.any?(e.to, fn {_n, a} -> a == addr end)
    end) || fail("No email found for #{addr}")
  end

  defp insert_subscriber!(email, status, unsubscribe_token) do
    now = DateTime.utc_now()
    id = Ecto.UUID.dump!(Ecto.UUID.generate())

    Repo.query!(
      """
      INSERT INTO newsletter_subscribers
        (id, email, status, unsubscribe_token, confirmed_at, inserted_at, updated_at)
      VALUES ($1, $2, $3, $4, $5, $6, $7)
      """,
      [id, email, status, unsubscribe_token, if(status == "active", do: now, else: nil), now, now]
    )
  end

  defp cleanup_subscribers_like!(pattern) do
    Repo.query!("DELETE FROM newsletter_subscribers WHERE email LIKE $1", [pattern])
  end

  defp cleanup_drops_for_user!(user_id) do
    from(d in Drop, where: d.user_id == ^user_id) |> Repo.delete_all()
  end

  defp drain_emails do
    receive do
      {:email, email} -> [email | drain_emails()]
    after
      0 -> []
    end
  end

  defp restore_env(key, nil), do: Application.delete_env(:elixir_drops, key)
  defp restore_env(key, val), do: Application.put_env(:elixir_drops, key, val)

  defp assert_worker_loaded! do
    assert(
      Code.ensure_loaded?(@worker) and function_exported?(@worker, :perform, 1),
      "Expected #{inspect(@worker)} with perform/1 to exist"
    )
  end

  defp assert(true, _msg), do: :ok
  defp assert(false, msg), do: fail(msg)

  defp fail(msg) do
    IO.puts(:stderr, "FAIL: #{msg}")
    System.halt(1)
  end
end

WeeklyDigestAcceptanceDriver.run(System.argv())
