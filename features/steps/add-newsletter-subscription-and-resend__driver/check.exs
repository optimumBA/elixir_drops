defmodule NewsletterAcceptanceDriver do
  @endpoint ElixirDropsWeb.Endpoint

  import Phoenix.ConnTest
  import Plug.Conn

  alias ElixirDrops.AccountsFixtures
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.DropsFixtures
  alias ElixirDrops.Repo

  @migrations_dir Path.join(["priv", "repo", "migrations"])
  @subscribe_response "If that email can be subscribed, check your inbox for a confirmation link."
  @confirm_subject "Confirm your ElixirDrops weekly digest"
  @confirm_body_prefix "Click the link below to confirm your weekly ElixirDrops digest subscription: "
  @confirm_button "Confirm subscription"
  @confirm_success "Your ElixirDrops weekly digest subscription is confirmed."
  @unsubscribe_button "Unsubscribe"
  @unsubscribe_success "You have been unsubscribed from the ElixirDrops weekly digest."
  @invalid_token_msg "This link is invalid or has expired."

  def run([mode]) do
    Ecto.Migrator.run(Repo, @migrations_dir, :up, all: true, log: false)

    case mode do
      "migration" -> check_migration()
      "subscribe" -> check_subscribe()
      "confirm_unsubscribe" -> check_confirm_unsubscribe()
      "pages_and_config" -> check_pages_and_config()
      "housekeeping_and_specs" -> check_housekeeping_and_specs()
      other -> fail("Unknown mode: #{other}")
    end
  end

  defp check_migration do
    assert_table_exists!()

    %{rows: col_rows} =
      Repo.query!("""
      SELECT column_name, column_default
      FROM information_schema.columns
      WHERE table_schema = 'public' AND table_name = 'newsletter_subscribers'
      """)

    cols = Map.new(col_rows, fn [name, default] -> {name, default} end)

    required = ~w(
      email status confirm_token confirm_token_expires_at confirmation_sent_at
      unsubscribe_token confirmed_at unsubscribed_at inserted_at updated_at
    )

    missing = Enum.reject(required, &Map.has_key?(cols, &1))
    assert(missing == [], "Missing columns on newsletter_subscribers: #{inspect(missing)}")

    status_default = cols["status"] || ""
    assert(String.contains?(status_default, "pending"), "Expected status default 'pending', got: #{inspect(status_default)}")

    %{rows: idx_rows} =
      Repo.query!("""
      SELECT indexdef
      FROM pg_indexes
      WHERE schemaname = 'public' AND tablename = 'newsletter_subscribers'
      """)

    has_unique_email_idx =
      Enum.any?(idx_rows, fn [def_str] ->
        String.contains?(def_str, "UNIQUE INDEX") and String.contains?(def_str, "email")
      end)

    assert(has_unique_email_idx, "Expected a UNIQUE index on email in newsletter_subscribers, got: #{inspect(idx_rows)}")

    # Find migration file(s) defining newsletter_subscribers and verify clean rollback + re-migrate
    mig_files =
      Path.wildcard(Path.join(@migrations_dir, "*.exs"))
      |> Enum.filter(fn path ->
        File.read!(path) |> String.contains?("newsletter_subscribers")
      end)

    assert(mig_files != [], "Expected a migration file mentioning newsletter_subscribers")

    versions =
      Enum.map(mig_files, fn path ->
        path
        |> Path.basename()
        |> String.split("_", parts: 2)
        |> hd()
        |> String.to_integer()
      end)

    min_version = Enum.min(versions)

    try do
      Ecto.Migrator.run(Repo, @migrations_dir, :down, to: min_version - 1, log: false)
      assert(not table_exists?(), "Expected rollback to drop newsletter_subscribers")
    after
      Ecto.Migrator.run(Repo, @migrations_dir, :up, all: true, log: false)
    end

    assert(table_exists?(), "Expected re-migration to recreate newsletter_subscribers")
    IO.puts("OK: migration")
  end

  defp check_subscribe do
    assert_table_exists!()
    cleanup_emails("%@newsletter-test.example")

    try do
      input_name = discover_subscribe_input_name!()

      # 1. Verify CSRF protection on POST /subscribe
      csrf_rejected =
        try do
          conn =
            build_conn()
            |> put_private(:plug_skip_csrf_protection, false)
            |> post("/subscribe", build_param_map(input_name, "csrf@newsletter-test.example"))

          conn.status in [403, 422]
        rescue
          Plug.CSRFProtection.InvalidCSRFTokenError -> true
        end

      assert(csrf_rejected, "Expected POST /subscribe without CSRF token to be rejected")
      drain_emails()

      # 2. New address (mixed case + surrounding whitespace)
      raw_email = "  Alice.New@Newsletter-Test.Example  "
      norm_email = "alice.new@newsletter-test.example"
      {status1, body1, emails1} = submit_subscribe(input_name, raw_email, {10, 1, 1, 1})
      assert(status1 < 500, "Expected non-500 on new subscribe, got #{status1}")
      assert(String.contains?(body1, @subscribe_response), "Expected subscribe response copy, got:\n#{body1}")
      assert(length(emails1) == 1, "Expected 1 confirmation email for new subscriber, got #{length(emails1)}")

      email1 = hd(emails1)
      assert(email1.from == {"ElixirDrops", "drops@elixirdrops.net"}, "Unexpected sender: #{inspect(email1.from)}")
      assert(email1.subject == @confirm_subject, "Unexpected subject: #{inspect(email1.subject)}")
      confirm_url1 = extract_confirm_url!(email1)
      token1 = extract_token!(confirm_url1, "/subscribe/confirm/")

      row1 = fetch_subscriber!(norm_email)
      assert(row1.status == "pending", "Expected pending status, got #{inspect(row1.status)}")
      assert(not is_nil(row1.confirm_token), "Expected confirm_token to be set")
      assert(not is_nil(row1.confirm_token_expires_at), "Expected confirm_token_expires_at to be set")
      assert(not is_nil(row1.confirmation_sent_at), "Expected confirmation_sent_at to be set")
      assert(not is_nil(row1.unsubscribe_token), "Expected unsubscribe_token to be set")

      # 3. Pending address within 1 hour -> same response, 0 additional emails (per-address 1/hr limit)
      {status2, body2, emails2} = submit_subscribe(input_name, norm_email, {10, 1, 1, 2})
      assert(status2 < 500, "Expected non-500 on pending re-subscribe, got #{status2}")
      assert(String.contains?(body2, @subscribe_response), "Expected same response for pending subscriber")
      assert(emails2 == [], "Expected 0 emails on second subscribe within 1 hour, got #{length(emails2)}")

      # 4. Active address (even with confirmation_sent_at > 1 hour ago) -> same response, stays active, 0 emails
      {c_status, c_body} = dispatch_and_follow(:post, "/subscribe/confirm/#{token1}", %{})
      assert(c_status < 500 and String.contains?(c_body, @confirm_success), "Failed to confirm subscriber")
      backdate_sent_at!(norm_email, 7200)

      {status3, body3, emails3} = submit_subscribe(input_name, norm_email, {10, 1, 1, 3})
      assert(status3 < 500, "Expected non-500 on active subscribe, got #{status3}")
      assert(String.contains?(body3, @subscribe_response), "Expected same response for active subscriber")
      assert(emails3 == [], "Expected 0 emails for active subscriber, got #{length(emails3)}")
      assert(fetch_subscriber!(norm_email).status == "active", "Active subscriber must stay active")

      # 5. Unsubscribed address -> may re-request confirmation as pending with fresh token
      unsub_token = fetch_subscriber!(norm_email).unsubscribe_token
      {u_status, u_body} = dispatch_and_follow(:post, "/unsubscribe/#{unsub_token}", %{})
      assert(u_status < 500 and String.contains?(u_body, @unsubscribe_success), "Failed to unsubscribe")
      backdate_sent_at!(norm_email, 7200)

      {status4, body4, emails4} = submit_subscribe(input_name, norm_email, {10, 1, 1, 4})
      assert(status4 < 500, "Expected non-500 on unsubscribed re-subscribe, got #{status4}")
      assert(String.contains?(body4, @subscribe_response), "Expected same response for unsubscribed re-subscribe")
      assert(length(emails4) == 1, "Expected 1 confirmation email for unsubscribed re-subscribe, got #{length(emails4)}")
      token4 = extract_confirm_url!(hd(emails4)) |> extract_token!("/subscribe/confirm/")
      assert(token4 != token1, "Expected a fresh confirmation token for re-subscribed address")
      assert(fetch_subscriber!(norm_email).status == "pending", "Expected re-subscribed status to be pending")

      # 6. Invalid email -> validation error, not persisted, 0 emails
      for bad <- ["not-an-email", ""] do
        {b_status, b_body, b_emails} = submit_subscribe(input_name, bad, {10, 1, 1, 5})
        assert(b_status < 500, "Invalid email #{inspect(bad)} returned 500")
        assert(not String.contains?(b_body, @subscribe_response), "Invalid email #{inspect(bad)} must not show subscribe success response")
        assert(b_emails == [], "Invalid email #{inspect(bad)} must send 0 emails")
        assert(fetch_subscriber(bad) == nil, "Invalid email #{inspect(bad)} must not be stored")
      end

      # 7. Per-IP rate limit: max 10 accepted requests per client IP per hour
      ip = {10, 88, :rand.uniform(200), :rand.uniform(200)}

      results =
        for i <- 1..11 do
          addr = "ip-limit-#{i}-#{System.unique_integer([:positive])}@newsletter-test.example"
          {st, _body, ems} = submit_subscribe(input_name, addr, ip)
          {i, st, length(ems), fetch_subscriber(addr) != nil}
        end

      first_10_emails = results |> Enum.take(10) |> Enum.map(&elem(&1, 2)) |> Enum.sum()
      {11, st11, ems11, stored11} = List.last(results)
      assert(first_10_emails == 10, "Expected first 10 requests from IP to send 10 emails, got #{first_10_emails}")
      assert(st11 < 500, "11th request from same IP must not 500, got #{st11}")
      assert(ems11 == 0 and not stored11, "11th request from same IP within hour must be rate-limited (emails=#{ems11}, stored=#{stored11})")

      IO.puts("OK: subscribe")
    after
      cleanup_emails("%@newsletter-test.example")
    end
  end

  defp check_confirm_unsubscribe do
    assert_table_exists!()
    cleanup_emails("%@confirm-test.example")

    try do
      input_name = discover_subscribe_input_name!()
      email = "bob-#{System.unique_integer([:positive])}@confirm-test.example"

      {_, _, emails} = submit_subscribe(input_name, email, {10, 2, 1, 1})
      assert(length(emails) == 1, "Expected 1 email to set up pending subscriber")
      confirm_token = extract_confirm_url!(hd(emails)) |> extract_token!("/subscribe/confirm/")

      row_before = fetch_subscriber!(email)
      diff_days = diff_seconds(row_before.confirm_token_expires_at, row_before.confirmation_sent_at) / 86_400
      assert(diff_days >= 6.9 and diff_days <= 7.1, "Expected confirm_token_expires_at to be 7 days, got #{diff_days} days")

      # GET /subscribe/confirm/:token renders 1 button and changes nothing
      {g_status, g_body} = dispatch_and_follow(:get, "/subscribe/confirm/#{confirm_token}", %{})
      assert(g_status == 200, "Expected 200 on GET /subscribe/confirm/:token, got #{g_status}")
      assert(String.contains?(g_body, @confirm_button), "Expected confirm page button '#{@confirm_button}'")
      assert(has_post_form?(g_body), "Expected a POST form on GET /subscribe/confirm/:token")

      row_after_get = fetch_subscriber!(email)
      assert(row_after_get.status == "pending" and is_nil(row_after_get.confirmed_at), "GET /subscribe/confirm/:token must not mutate state")

      # POST /subscribe/confirm/:token activates pending subscriber
      {p_status, p_body} = dispatch_and_follow(:post, "/subscribe/confirm/#{confirm_token}", %{})
      assert(p_status < 500, "Expected non-500 on POST confirm, got #{p_status}")
      assert(String.contains?(p_body, @confirm_success), "Expected confirm success copy, got:\n#{p_body}")

      row_active = fetch_subscriber!(email)
      assert(row_active.status == "active", "Expected status active after POST confirm")
      assert(not is_nil(row_active.confirmed_at), "Expected confirmed_at to be set")
      assert(not is_nil(row_active.unsubscribe_token), "Expected unsubscribe_token to be present")

      # Re-confirming an already active subscriber fails cleanly without 500
      {re_status, re_body} = dispatch_and_follow(:post, "/subscribe/confirm/#{confirm_token}", %{})
      assert(re_status < 500, "Re-confirming must not 500")
      assert(String.contains?(re_body, @invalid_token_msg), "Re-confirming must show invalid/expired token copy")

      # Expired token (> 7 days) cannot confirm
      exp_email = "expired-#{System.unique_integer([:positive])}@confirm-test.example"
      {_, _, exp_emails} = submit_subscribe(input_name, exp_email, {10, 2, 1, 2})
      exp_token = extract_confirm_url!(hd(exp_emails)) |> extract_token!("/subscribe/confirm/")

      Repo.query!(
        "UPDATE newsletter_subscribers SET confirm_token_expires_at = $1 WHERE email = $2",
        [DateTime.add(DateTime.utc_now(), -60, :second), exp_email]
      )

      {eg_status, eg_body} = dispatch_and_follow(:get, "/subscribe/confirm/#{exp_token}", %{})
      assert(eg_status < 500 and String.contains?(eg_body, @invalid_token_msg), "GET expired token must return non-500 with invalid/expired copy")

      {ep_status, ep_body} = dispatch_and_follow(:post, "/subscribe/confirm/#{exp_token}", %{})
      assert(ep_status < 500 and String.contains?(ep_body, @invalid_token_msg), "POST expired token must return non-500 with invalid/expired copy")
      assert(fetch_subscriber!(exp_email).status == "pending", "Expired token must not activate subscriber")

      # Unknown tokens return non-500 with invalid/expired copy
      for {verb, path} <- [
            {:get, "/subscribe/confirm/unknown-token-xyz"},
            {:post, "/subscribe/confirm/unknown-token-xyz"},
            {:get, "/unsubscribe/unknown-token-xyz"},
            {:post, "/unsubscribe/unknown-token-xyz"}
          ] do
        {st, body} = dispatch_and_follow(verb, path, %{})
        assert(st < 500, "#{verb} #{path} returned #{st}")
        assert(String.contains?(body, @invalid_token_msg), "#{verb} #{path} missing invalid/expired copy")
      end

      # GET /unsubscribe/:token renders 1 button and changes nothing
      unsub_token = row_active.unsubscribe_token
      {ug_status, ug_body} = dispatch_and_follow(:get, "/unsubscribe/#{unsub_token}", %{})
      assert(ug_status == 200, "Expected 200 on GET /unsubscribe/:token, got #{ug_status}")
      assert(String.contains?(ug_body, @unsubscribe_button), "Expected unsubscribe page button '#{@unsubscribe_button}'")
      assert(has_post_form?(ug_body), "Expected a POST form on GET /unsubscribe/:token")
      assert(fetch_subscriber!(email).status == "active", "GET /unsubscribe/:token must not mutate state")

      # POST /unsubscribe/:token sets unsubscribed and clears confirm_token and unsubscribe_token
      {up_status, up_body} = dispatch_and_follow(:post, "/unsubscribe/#{unsub_token}", %{})
      assert(up_status < 500, "Expected non-500 on POST unsubscribe, got #{up_status}")
      assert(String.contains?(up_body, @unsubscribe_success), "Expected unsubscribe success copy, got:\n#{up_body}")

      row_unsub = fetch_subscriber!(email)
      assert(row_unsub.status == "unsubscribed", "Expected status unsubscribed")
      assert(not is_nil(row_unsub.unsubscribed_at), "Expected unsubscribed_at to be set")
      assert(is_nil(row_unsub.confirm_token), "Expected confirm_token to be cleared on unsubscribe")
      assert(is_nil(row_unsub.unsubscribe_token), "Expected unsubscribe_token to be cleared on unsubscribe")

      # Reusing cleared unsubscribe token returns non-500 with invalid/expired copy
      {ru_status, ru_body} = dispatch_and_follow(:post, "/unsubscribe/#{unsub_token}", %{})
      assert(ru_status < 500 and String.contains?(ru_body, @invalid_token_msg), "Reusing cleared unsubscribe token must show invalid/expired copy")

      IO.puts("OK: confirm_unsubscribe")
    after
      cleanup_emails("%@confirm-test.example")
    end
  end

  defp check_pages_and_config do
    assert_table_exists!()
    cleanup_emails("%@disabled-test.example")

    user = AccountsFixtures.user_fixture()
    drop = DropsFixtures.drop_fixture(%Drop{}, user, %{title: "Newsletter Form Drop", body: "Some Elixir tip"})

    try do
      # 1. Enabled Drop page and /archive render POST /subscribe form
      {arch_st, arch_body} = dispatch_and_follow(:get, "/archive", %{})
      assert(arch_st == 200, "Expected 200 on /archive")
      assert_subscribe_form!(arch_body, "/archive")

      {drop_st, drop_body} = dispatch_and_follow(:get, "/d/#{drop.short_id}/#{drop.slug}", %{})
      assert(drop_st == 200, "Expected 200 on /d/#{drop.short_id}")
      assert_subscribe_form!(drop_body, "/d/#{drop.short_id}/#{drop.slug}")

      # 2. /privacy route is NOT added
      priv_conn = get(build_conn(), "/privacy")
      assert(priv_conn.status == 404, "Expected /privacy to return 404, got #{priv_conn.status}")

      # 3. /auth/* routes remain unchanged
      auth_paths =
        ElixirDropsWeb.Router
        |> Phoenix.Router.routes()
        |> Enum.filter(&String.starts_with?(&1.path, "/auth/"))
        |> Enum.map(& &1.path)
        |> Enum.sort()

      assert(
        auth_paths == ["/auth/github", "/auth/github/callback", "/auth/logout"],
        "Unexpected /auth/* routes: #{inspect(auth_paths)}"
      )

      # 4. :dev and :test adapters remain untouched; prod keeps Swoosh.ApiClient.Req
      dev_cfg = Config.Reader.read!("config/config.exs", env: :dev)
      test_cfg = Config.Reader.read!("config/config.exs", env: :test)
      prod_cfg = Config.Reader.read!("config/prod.exs", env: :prod)

      assert(get_in(dev_cfg, [:elixir_drops, ElixirDrops.Mailer, :adapter]) == Swoosh.Adapters.Local, ":dev mailer adapter changed")
      assert(get_in(test_cfg, [:elixir_drops, ElixirDrops.Mailer, :adapter]) == Swoosh.Adapters.Test, ":test mailer adapter changed")
      assert(get_in(prod_cfg, [:swoosh, :api_client]) == Swoosh.ApiClient.Req, "prod swoosh api_client changed")

      # 5. Evaluate config/runtime.exs in :prod with RESEND_API_KEY set, unset, and empty
      enabled_prod = eval_prod_runtime("re_test_live_123")
      mailer_prod = Keyword.get(enabled_prod, ElixirDrops.Mailer, [])
      assert(mailer_prod[:adapter] == Swoosh.Adapters.Resend, "Expected Swoosh.Adapters.Resend when RESEND_API_KEY is set, got: #{inspect(mailer_prod)}")
      assert(mailer_prod[:api_key] == "re_test_live_123", "Expected api_key from RESEND_API_KEY")

      for {label, key_val} <- [{"unset", nil}, {"empty", ""}] do
        disabled_prod = eval_prod_runtime(key_val)
        disabled_mailer = Keyword.get(disabled_prod, ElixirDrops.Mailer, [])
        assert(disabled_mailer[:adapter] != Swoosh.Adapters.Resend, "RESEND_API_KEY #{label} must not configure Swoosh.Adapters.Resend")

        # Apply non-infrastructure config keys from disabled_prod to verify disabled behavior
        infra_keys = [
          ElixirDrops.Repo,
          ElixirDropsWeb.Endpoint,
          ElixirDrops.Mailer,
          :dns_cluster_query,
          :wallaby_auth,
          :s3,
          :sponsor_qa_github_usernames
        ]

        feature_cfg = Keyword.drop(disabled_prod, infra_keys)
        assert(feature_cfg != [], "Expected config/runtime.exs to set a disabled subscription flag when RESEND_API_KEY is #{label}")

        previous =
          Enum.map(feature_cfg, fn {k, _v} ->
            {k, Application.fetch_env(:elixir_drops, k)}
          end)

        try do
          Enum.each(feature_cfg, fn {k, v} -> Application.put_env(:elixir_drops, k, v) end)

          {d_arch_st, d_arch_body} = dispatch_and_follow(:get, "/archive", %{})
          assert(d_arch_st == 200, "Expected /archive 200 when disabled (#{label})")
          assert(not has_subscribe_form?(d_arch_body), "Expected no subscribe form on /archive when disabled (#{label})")

          {d_drop_st, d_drop_body} = dispatch_and_follow(:get, "/d/#{drop.short_id}/#{drop.slug}", %{})
          assert(d_drop_st == 200, "Expected /d/:short_id 200 when disabled (#{label})")
          assert(not has_subscribe_form?(d_drop_body), "Expected no subscribe form on /d/:short_id when disabled (#{label})")

          drain_emails()
          post_conn = post(build_conn(), "/subscribe", %{"email" => "disabled-#{label}@disabled-test.example"})
          assert(post_conn.status == 404, "Expected POST /subscribe to return 404 when disabled (#{label}), got #{post_conn.status}")
          assert(drain_emails() == [], "Expected zero emails sent when disabled (#{label})")
        after
          Enum.each(previous, fn
            {k, {:ok, v}} -> Application.put_env(:elixir_drops, k, v)
            {k, :error} -> Application.delete_env(:elixir_drops, k)
          end)
        end
      end

      # 6. No committed Resend secrets in config or env sample
      for path <- ["config/runtime.exs", "config/prod.exs", "config/config.exs", ".env.prod.sample"] do
        content = File.read!(path)
        assert(not Regex.match?(~r/re_[A-Za-z0-9_]{10,}/, content), "Possible committed Resend key in #{path}")
      end

      IO.puts("OK: pages_and_config")
    after
      Repo.query!("DELETE FROM drops WHERE id = $1", [Ecto.UUID.dump!(drop.id)])
      Repo.query!("DELETE FROM users WHERE id = $1", [Ecto.UUID.dump!(user.id)])
      cleanup_emails("%@disabled-test.example")
    end
  end

  defp check_housekeeping_and_specs do
    assert_table_exists!()

    # 1. .env.prod.sample includes RESEND_API_KEY= placeholder
    env_sample = File.read!(".env.prod.sample")
    assert(Regex.match?(~r/^RESEND_API_KEY=$/m, env_sample), "Expected RESEND_API_KEY= placeholder in .env.prod.sample")

    # 2. priv/repo/sanitize_prod_data.exs deletes all newsletter_subscribers rows
    {:error, :checked} =
      Repo.transaction(fn ->
        _user = AccountsFixtures.user_fixture()

        Repo.query!(
          """
          INSERT INTO newsletter_subscribers (id, email, status, inserted_at, updated_at)
          VALUES ($1, $2, 'pending', NOW(), NOW())
          """,
          [Ecto.UUID.bingenerate(), "sanitize-check@example.com"]
        )

        assert(Repo.aggregate("newsletter_subscribers", :count, :id) > 0, "Failed to seed newsletter_subscribers row")

        ExUnit.CaptureIO.capture_io(fn ->
          Code.eval_file("priv/repo/sanitize_prod_data.exs")
        end)

        remaining = Repo.aggregate("newsletter_subscribers", :count, :id)
        assert(remaining == 0, "Expected sanitize_prod_data.exs to delete all newsletter_subscribers rows, found #{remaining}")
        Repo.rollback(:checked)
      end)

    # 3. spec/domain.md, spec/http.md, spec/coverage.md updated
    domain = File.read!("spec/domain.md")
    http = File.read!("spec/http.md")
    coverage = File.read!("spec/coverage.md")

    assert(String.contains?(domain, "newsletter_subscribers"), "spec/domain.md must document newsletter_subscribers")
    assert(String.contains?(http, "/subscribe"), "spec/http.md must document /subscribe")
    assert(String.contains?(http, "/subscribe/confirm/:token"), "spec/http.md must document /subscribe/confirm/:token")
    assert(String.contains?(http, "/unsubscribe/:token"), "spec/http.md must document /unsubscribe/:token")
    assert(
      String.contains?(coverage, "newsletter") or String.contains?(coverage, "/subscribe"),
      "spec/coverage.md must document newsletter coverage"
    )

    IO.puts("OK: housekeeping_and_specs")
  end

  # --- Helpers ---

  defp diff_seconds(%DateTime{} = a, %DateTime{} = b), do: DateTime.diff(a, b, :second)
  defp diff_seconds(%NaiveDateTime{} = a, %NaiveDateTime{} = b), do: NaiveDateTime.diff(a, b, :second)

  defp eval_prod_runtime(resend_api_key) do
    tmp = Path.join(System.tmp_dir!(), "ed_runtime_check_#{System.unique_integer([:positive])}")
    ebin = Path.join([tmp, "elixir_drops", "ebin"])
    priv = Path.join([tmp, "elixir_drops", "priv"])
    File.mkdir_p!(ebin)
    File.mkdir_p!(priv)
    File.write!(Path.join(priv, "REVISION"), "testrev\n")
    File.write!(Path.join(ebin, "elixir_drops.app"), ~s({application, elixir_drops, [{vsn, "0.1.0"}]}.\n))

    base_env = [
      {"DATABASE_URL", "ecto://u:p@h/d"},
      {"SECRET_KEY_BASE", String.duplicate("a", 64)},
      {"GITHUB_CLIENT_ID", "id"},
      {"GITHUB_CLIENT_SECRET", "sec"},
      {"APPSIGNAL_APP_ENV", "prod"},
      {"APPSIGNAL_PUSH_API_KEY", "key"},
      {"WALLABY_AUTH_USERNAME", "u"},
      {"WALLABY_AUTH_PASSWORD", "p"},
      {"AWS_ACCESS_KEY_ID", "a"},
      {"BUCKET_NAME", "b"},
      {"AWS_ENDPOINT_URL_S3", "https://s3.example"},
      {"AWS_REGION", "us-east-1"},
      {"AWS_SECRET_ACCESS_KEY", "s"}
    ]

    env =
      case resend_api_key do
        nil -> [{"RESEND_API_KEY", nil} | base_env]
        val -> [{"RESEND_API_KEY", val} | base_env]
      end

    expr = ~S"""
    cfg = Config.Reader.read!("config/runtime.exs", env: :prod)
    IO.write(Base.encode64(:erlang.term_to_binary(Keyword.get(cfg, :elixir_drops, []))))
    """

    try do
      {out, status} = System.cmd("elixir", ["-pa", ebin, "-e", expr], env: env, stderr_to_stdout: true)
      assert(status == 0, "config/runtime.exs failed to evaluate in :prod (RESEND_API_KEY=#{inspect(resend_api_key)}):\n#{out}")
      out |> String.trim() |> Base.decode64!() |> :erlang.binary_to_term()
    after
      File.rm_rf!(tmp)
    end
  end

  defp discover_subscribe_input_name! do
    {status, body} = dispatch_and_follow(:get, "/archive", %{})
    assert(status == 200, "Expected 200 from GET /archive, got #{status}")
    {:ok, doc} = Floki.parse_document(body)

    forms =
      doc
      |> Floki.find("form")
      |> Enum.filter(fn form ->
        action = Floki.attribute(form, "action") |> List.first()
        method = (Floki.attribute(form, "method") |> List.first() || "get") |> String.downcase()
        action == "/subscribe" and method == "post"
      end)

    assert(forms != [], "Expected a POST /subscribe form on /archive")
    form = hd(forms)

    input =
      form
      |> Floki.find("input")
      |> Enum.find(fn inp ->
        type = (Floki.attribute(inp, "type") |> List.first() || "text") |> String.downcase()
        name = Floki.attribute(inp, "name") |> List.first() || ""
        type in ["email", "text"] and name != "" and name != "_csrf_token"
      end)

    assert(not is_nil(input), "Expected an email input inside POST /subscribe form")
    Floki.attribute(input, "name") |> List.first()
  end

  defp assert_subscribe_form!(html, page_label) do
    assert(has_subscribe_form?(html), "Expected POST /subscribe form on #{page_label}")
    assert(String.contains?(html, "Email address"), "Expected label 'Email address' on #{page_label}")
    assert(String.contains?(html, "Subscribe"), "Expected button 'Subscribe' on #{page_label}")
  end

  defp has_subscribe_form?(html) do
    {:ok, doc} = Floki.parse_document(html)

    doc
    |> Floki.find("form")
    |> Enum.any?(fn form ->
      action = Floki.attribute(form, "action") |> List.first()
      method = (Floki.attribute(form, "method") |> List.first() || "get") |> String.downcase()
      action == "/subscribe" and method == "post"
    end)
  end

  defp has_post_form?(html) do
    {:ok, doc} = Floki.parse_document(html)

    doc
    |> Floki.find("form")
    |> Enum.any?(fn form ->
      method = (Floki.attribute(form, "method") |> List.first() || "get") |> String.downcase()
      method == "post"
    end)
  end

  defp submit_subscribe(input_name, email_value, remote_ip) do
    drain_emails()
    params = build_param_map(input_name, email_value)
    conn = %{build_conn() | remote_ip: remote_ip}
    conn = post(conn, "/subscribe", params)
    {status, body} = follow_if_redirect(conn)
    {status, body, drain_emails()}
  end

  defp dispatch_and_follow(verb, path, params) do
    conn =
      case verb do
        :get -> get(build_conn(), path, params)
        :post -> post(build_conn(), path, params)
      end

    follow_if_redirect(conn)
  end

  defp follow_if_redirect(%{status: status} = conn) when status in [301, 302, 303] do
    loc = get_resp_header(conn, "location") |> List.first()
    next_conn = conn |> recycle() |> get(loc)
    {next_conn.status, next_conn.resp_body}
  end

  defp follow_if_redirect(conn), do: {conn.status, conn.resp_body}

  defp build_param_map(input_name, value) do
    Plug.Conn.Query.decode("#{input_name}=#{URI.encode_www_form(value)}")
  end

  defp extract_confirm_url!(email) do
    body = email.text_body || email.html_body || ""
    assert(String.contains?(body, @confirm_body_prefix), "Expected confirmation body prefix in email:\n#{body}")

    case Regex.run(~r{#{Regex.escape(@confirm_body_prefix)}(https?://[^\s<"]+)}, body) do
      [_, url] -> url
      _ -> fail("Could not extract confirm_url from email body:\n#{body}")
    end
  end

  defp extract_token!(url, prefix) do
    uri = URI.parse(url)
    path = uri.path || ""
    assert(String.starts_with?(path, prefix), "Expected URL path starting with #{prefix}, got #{path}")
    String.replace_prefix(path, prefix, "")
  end

  defp drain_emails do
    receive do
      {:email, email} -> [email | drain_emails()]
    after
      0 -> []
    end
  end

  defp table_exists? do
    %{rows: [[exists]]} =
      Repo.query!("""
      SELECT EXISTS (
        SELECT 1 FROM information_schema.tables
        WHERE table_schema = 'public' AND table_name = 'newsletter_subscribers'
      )
      """)

    exists
  end

  defp assert_table_exists! do
    assert(table_exists?(), "newsletter_subscribers table does not exist")
  end

  defp fetch_subscriber(email) do
    %{rows: rows, columns: cols} =
      Repo.query!(
        """
        SELECT email, status, confirm_token, confirm_token_expires_at,
               confirmation_sent_at, unsubscribe_token, confirmed_at, unsubscribed_at
        FROM newsletter_subscribers
        WHERE email = $1
        LIMIT 1
        """,
        [email]
      )

    case rows do
      [row] ->
        cols
        |> Enum.map(&String.to_atom/1)
        |> Enum.zip(row)
        |> Map.new()

      [] ->
        nil
    end
  end

  defp fetch_subscriber!(email) do
    fetch_subscriber(email) || fail("Expected subscriber row for #{email}, found none")
  end

  defp backdate_sent_at!(email, seconds_ago) do
    Repo.query!(
      "UPDATE newsletter_subscribers SET confirmation_sent_at = $1 WHERE email = $2",
      [DateTime.add(DateTime.utc_now(), -seconds_ago, :second), email]
    )
  end

  defp cleanup_emails(pattern) do
    if table_exists?() do
      Repo.query!("DELETE FROM newsletter_subscribers WHERE email LIKE $1", [pattern])
    end
  end

  defp assert(true, _msg), do: :ok
  defp assert(false, msg), do: fail(msg)

  defp fail(msg) do
    IO.puts(:stderr, "FAIL: #{msg}")
    System.halt(1)
  end
end

NewsletterAcceptanceDriver.run(System.argv())
