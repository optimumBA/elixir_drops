defmodule ElixirDrops.Newsletter do
  @moduledoc """
  Context for double-opt-in newsletter subscriptions and weekly digests.
  """

  use Phoenix.VerifiedRoutes,
    endpoint: ElixirDropsWeb.Endpoint,
    router: ElixirDropsWeb.Router,
    statics: []

  import Ecto.Query, only: [from: 2]

  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Mailer
  alias ElixirDrops.Newsletter.Email
  alias ElixirDrops.Newsletter.NewsletterDigestDelivery
  alias ElixirDrops.Newsletter.NewsletterSubscriber
  alias ElixirDrops.Newsletter.RateLimiter
  alias ElixirDrops.Repo

  @type client_ip :: RateLimiter.client_ip()
  @type confirm_url_fun :: (String.t() -> String.t())
  @type digest_result :: :ok | {:error, term()}
  @type opts :: keyword()
  @type subscribe_result ::
          {:ok, :accepted}
          | {:error, :disabled | :rate_limited | Ecto.Changeset.t()}
  @type subscriber :: NewsletterSubscriber.t()
  @type token_result :: {:ok, subscriber()} | {:error, :invalid_token}

  @active_status "active"
  @address_rate_limit_seconds 3_600
  @confirm_token_ttl_seconds 7 * 86_400
  @digest_window_seconds 7 * 86_400
  @pending_status "pending"
  @token_bytes 32

  @doc """
  Returns whether newsletter subscriptions are enabled in the current environment.
  """
  @spec enabled?() :: boolean()
  def enabled? do
    Application.get_env(:elixir_drops, :newsletter_enabled, false) == true
  end

  @doc """
  Validates, rate-limits, persists, and sends a double-opt-in confirmation email when appropriate.
  """
  @spec subscribe(term(), client_ip(), confirm_url_fun(), opts()) :: subscribe_result()
  def subscribe(raw_email, client_ip, confirm_url_fun, opts \\ [])
      when is_function(confirm_url_fun, 1) do
    if enabled?() do
      do_subscribe(raw_email, client_ip, confirm_url_fun, opts)
    else
      {:error, :disabled}
    end
  end

  @doc """
  Looks up a pending subscriber whose confirmation token is valid and not expired.
  Does not mutate state.
  """
  @spec get_pending_by_confirm_token(term(), opts()) :: subscriber() | nil
  def get_pending_by_confirm_token(token, opts \\ [])

  def get_pending_by_confirm_token(token, opts) when is_binary(token) and token != "" do
    now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)

    token
    |> pending_confirm_query()
    |> Repo.one()
    |> unexpired_pending_subscriber(now)
  end

  def get_pending_by_confirm_token(_token, _opts), do: nil

  @doc """
  Confirms a pending subscriber with a valid non-expired confirmation token.
  """
  @spec confirm_subscription(term(), opts()) :: token_result()
  def confirm_subscription(token, opts \\ [])

  def confirm_subscription(token, opts) when is_binary(token) and token != "" do
    now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)
    query = from(s in pending_confirm_query(token), lock: "FOR UPDATE")

    case Repo.transaction(fn -> do_confirm_subscription(Repo.one(query), now) end) do
      {:ok, result} -> result
      {:error, _reason} -> {:error, :invalid_token}
    end
  end

  def confirm_subscription(_token, _opts), do: {:error, :invalid_token}

  @doc """
  Looks up a subscriber by an active unsubscribe token.
  Does not mutate state.
  """
  @spec get_by_unsubscribe_token(term()) :: subscriber() | nil
  def get_by_unsubscribe_token(token) when is_binary(token) and token != "" do
    token
    |> unsubscribe_token_query()
    |> Repo.one()
  end

  def get_by_unsubscribe_token(_token), do: nil

  @doc """
  Unsubscribes the subscriber matching `token` and clears both confirmation and unsubscribe tokens.
  """
  @spec unsubscribe(term(), opts()) :: token_result()
  def unsubscribe(token, opts \\ [])

  def unsubscribe(token, opts) when is_binary(token) and token != "" do
    now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)
    query = from(s in unsubscribe_token_query(token), lock: "FOR UPDATE")

    case Repo.transaction(fn -> do_unsubscribe(Repo.one(query), now) end) do
      {:ok, result} -> result
      {:error, _reason} -> {:error, :invalid_token}
    end
  end

  def unsubscribe(_token, _opts), do: {:error, :invalid_token}

  @doc """
  Delivers the weekly digest of Drops published in the past 7 days to unmailed active subscribers.
  """
  @spec deliver_weekly_digest(opts()) :: digest_result()
  def deliver_weekly_digest(opts \\ []) do
    if enabled?() do
      now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)
      deliver_weekly_digest_for_time(now)
    else
      :ok
    end
  end

  defp do_subscribe(raw_email, client_ip, confirm_url_fun, opts) do
    rate_limiter = Keyword.get(opts, :rate_limiter, RateLimiter)
    now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)

    with {:ok, %NewsletterSubscriber{email: email}} <-
           %{email: raw_email}
           |> NewsletterSubscriber.email_changeset()
           |> Ecto.Changeset.apply_action(:validate),
         true <- RateLimiter.allow?(client_ip, rate_limiter) do
      process_subscriber(email, confirm_url_fun, now)
    else
      {:error, %Ecto.Changeset{} = changeset} -> {:error, changeset}
      false -> {:error, :rate_limited}
    end
  end

  defp process_subscriber(email, confirm_url_fun, now) do
    case Repo.get_by(NewsletterSubscriber, email: email) do
      nil ->
        create_pending_subscriber(email, confirm_url_fun, now)

      %NewsletterSubscriber{status: @active_status} ->
        {:ok, :accepted}

      %NewsletterSubscriber{} ->
        resend_confirmation_locked(email, confirm_url_fun, now)
    end
  end

  defp resend_confirmation_locked(email, confirm_url_fun, now) do
    query = from(s in NewsletterSubscriber, where: s.email == ^email, lock: "FOR UPDATE")

    case Repo.transaction(fn -> lock_and_resend(query, now) end) do
      {:ok, {:send, updated_email, confirm_token}} ->
        deliver_confirmation(updated_email, confirm_token, confirm_url_fun)
        {:ok, :accepted}

      _other ->
        {:ok, :accepted}
    end
  end

  defp lock_and_resend(query, now) do
    case Repo.one(query) do
      %NewsletterSubscriber{status: @active_status} ->
        :skip

      %NewsletterSubscriber{} = subscriber ->
        maybe_resend_confirmation(subscriber, now)

      nil ->
        :skip
    end
  end

  defp pending_confirm_query(token) do
    from(s in NewsletterSubscriber,
      where: s.confirm_token == ^token and s.status == @pending_status
    )
  end

  defp unsubscribe_token_query(token) do
    from(s in NewsletterSubscriber, where: s.unsubscribe_token == ^token)
  end

  defp unexpired_pending_subscriber(
         %NewsletterSubscriber{confirm_token_expires_at: %DateTime{} = expires_at} = subscriber,
         now
       ) do
    if DateTime.compare(expires_at, now) != :lt, do: subscriber
  end

  defp unexpired_pending_subscriber(_subscriber, _now), do: nil

  defp do_confirm_subscription(subscriber, now) do
    case unexpired_pending_subscriber(subscriber, now) do
      %NewsletterSubscriber{} = pending ->
        pending
        |> NewsletterSubscriber.changeset(%{
          confirm_token: nil,
          confirm_token_expires_at: nil,
          confirmed_at: now,
          status: @active_status
        })
        |> Repo.update()

      nil ->
        {:error, :invalid_token}
    end
  end

  defp do_unsubscribe(%NewsletterSubscriber{} = subscriber, now) do
    subscriber
    |> NewsletterSubscriber.changeset(%{
      confirm_token: nil,
      confirm_token_expires_at: nil,
      status: "unsubscribed",
      unsubscribe_token: nil,
      unsubscribed_at: now
    })
    |> Repo.update()
  end

  defp do_unsubscribe(nil, _now), do: {:error, :invalid_token}

  defp create_pending_subscriber(email, confirm_url_fun, now) do
    confirm_token = generate_token()

    attrs = %{
      confirm_token: confirm_token,
      confirm_token_expires_at: DateTime.add(now, @confirm_token_ttl_seconds, :second),
      confirmation_sent_at: now,
      email: email,
      status: @pending_status,
      unsubscribe_token: generate_token()
    }

    result =
      %NewsletterSubscriber{}
      |> NewsletterSubscriber.changeset(attrs)
      |> Repo.insert()

    case result do
      {:ok, subscriber} ->
        deliver_confirmation(subscriber.email, confirm_token, confirm_url_fun)
        {:ok, :accepted}

      {:error, _changeset} ->
        {:ok, :accepted}
    end
  end

  defp maybe_resend_confirmation(subscriber, now) do
    if within_address_rate_limit?(subscriber.confirmation_sent_at, now) do
      :skip
    else
      confirm_token = generate_token()
      unsubscribe_token = subscriber.unsubscribe_token || generate_token()

      attrs = %{
        confirm_token: confirm_token,
        confirm_token_expires_at: DateTime.add(now, @confirm_token_ttl_seconds, :second),
        confirmation_sent_at: now,
        confirmed_at: nil,
        status: @pending_status,
        unsubscribe_token: unsubscribe_token,
        unsubscribed_at: nil
      }

      result =
        subscriber
        |> NewsletterSubscriber.changeset(attrs)
        |> Repo.update()

      case result do
        {:ok, updated} -> {:send, updated.email, confirm_token}
        {:error, _changeset} -> :skip
      end
    end
  end

  defp within_address_rate_limit?(%DateTime{} = sent_at, now) do
    DateTime.diff(now, sent_at, :second) < @address_rate_limit_seconds
  end

  defp within_address_rate_limit?(_sent_at, _now), do: false

  defp deliver_confirmation(email, confirm_token, confirm_url_fun) do
    confirm_url = confirm_url_fun.(confirm_token)

    email
    |> Email.confirmation_email(confirm_url)
    |> Mailer.deliver()
  end

  defp generate_token do
    @token_bytes
    |> :crypto.strong_rand_bytes()
    |> Base.url_encode64(padding: false)
  end

  defp deliver_weekly_digest_for_time(now) do
    case list_recent_drops(now) do
      [] ->
        :ok

      drops ->
        iso_week = iso_week_label(now)
        subscribers = list_unmailed_active_subscribers(iso_week)
        deliver_to_subscribers(subscribers, drops, iso_week, now)
    end
  end

  defp list_recent_drops(now) do
    cutoff =
      now
      |> DateTime.add(-@digest_window_seconds, :second)
      |> DateTime.to_naive()

    query =
      from(d in Drop,
        where: d.inserted_at >= ^cutoff,
        order_by: [desc: d.inserted_at, desc: d.id]
      )

    Repo.all(query)
  end

  defp iso_week_label(now) do
    {iso_year, iso_week} =
      now
      |> DateTime.to_date()
      |> Date.to_erl()
      |> :calendar.iso_week_number()

    padded_week =
      iso_week
      |> Integer.to_string()
      |> String.pad_leading(2, "0")

    "#{iso_year}-W#{padded_week}"
  end

  defp list_unmailed_active_subscribers(iso_week) do
    query =
      from(s in NewsletterSubscriber,
        left_join: d in NewsletterDigestDelivery,
        on: d.newsletter_subscriber_id == s.id and d.iso_week == ^iso_week,
        where: s.status == @active_status and not is_nil(s.unsubscribe_token) and is_nil(d.id),
        order_by: [asc: s.inserted_at, asc: s.id]
      )

    Repo.all(query)
  end

  defp deliver_to_subscribers([], _drops, _iso_week, _now), do: :ok

  defp deliver_to_subscribers([subscriber | rest], drops, iso_week, now) do
    case claim_and_send_digest(subscriber, drops, iso_week, now) do
      :ok -> deliver_to_subscribers(rest, drops, iso_week, now)
      {:error, reason} -> {:error, reason}
    end
  end

  defp claim_and_send_digest(subscriber, drops, iso_week, now) do
    row = %{
      id: Ecto.UUID.generate(),
      inserted_at: now,
      iso_week: iso_week,
      newsletter_subscriber_id: subscriber.id
    }

    case Repo.insert_all(
           NewsletterDigestDelivery,
           [row],
           on_conflict: :nothing,
           conflict_target: [:newsletter_subscriber_id, :iso_week]
         ) do
      {1, _rows} ->
        send_digest_email(subscriber, drops, iso_week)

      {0, _rows} ->
        :ok
    end
  end

  defp send_digest_email(subscriber, drops, iso_week) do
    unsubscribe_url = url(~p"/unsubscribe/#{subscriber.unsubscribe_token}")
    drop_url_fun = fn drop -> url(~p"/d/#{drop.short_id}/#{drop.slug}") end
    email = Email.weekly_digest_email(subscriber.email, drops, unsubscribe_url, drop_url_fun)

    case Mailer.deliver(email) do
      {:ok, _metadata} ->
        :ok

      {:error, reason} ->
        delete_delivery_claim(subscriber.id, iso_week)
        {:error, reason}
    end
  end

  defp delete_delivery_claim(subscriber_id, iso_week) do
    query =
      from(d in NewsletterDigestDelivery,
        where: d.newsletter_subscriber_id == ^subscriber_id and d.iso_week == ^iso_week
      )

    Repo.delete_all(query)
  end
end
