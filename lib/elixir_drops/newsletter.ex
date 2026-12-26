defmodule ElixirDrops.Newsletter do
  @moduledoc """
  Context for double-opt-in newsletter subscriptions.
  """

  import Ecto.Query, only: [from: 2]

  alias ElixirDrops.Mailer
  alias ElixirDrops.Newsletter.Email
  alias ElixirDrops.Newsletter.NewsletterSubscriber
  alias ElixirDrops.Newsletter.RateLimiter
  alias ElixirDrops.Repo

  @type client_ip :: RateLimiter.client_ip()
  @type confirm_url_fun :: (String.t() -> String.t())
  @type opts :: keyword()
  @type subscribe_result ::
          {:ok, :accepted}
          | {:error, :disabled | :rate_limited | Ecto.Changeset.t()}
  @type subscriber :: NewsletterSubscriber.t()
  @type token_result :: {:ok, subscriber()} | {:error, :invalid_token}

  @address_rate_limit_seconds 3_600
  @confirm_token_ttl_seconds 7 * 86_400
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

      %NewsletterSubscriber{status: "active"} ->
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
      %NewsletterSubscriber{status: "active"} ->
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
          status: "active"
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
end
