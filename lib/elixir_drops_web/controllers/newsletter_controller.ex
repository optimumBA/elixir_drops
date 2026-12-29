defmodule ElixirDropsWeb.NewsletterController do
  @moduledoc """
  Handles double-opt-in newsletter subscription, confirmation, and unsubscribe flows.
  """

  use ElixirDropsWeb, :controller

  alias ElixirDrops.Newsletter

  @type conn :: Plug.Conn.t()
  @type params :: map()

  @confirm_success_message "Your ElixirDrops weekly digest subscription is confirmed."
  @invalid_email_message "Please enter a valid email address."
  @invalid_link_heading "Invalid link"
  @invalid_token_message "This link is invalid or has expired."
  @rate_limited_message "Too many subscription requests. Please try again later."
  @subscribe_message "If that email can be subscribed, check your inbox for a confirmation link."
  @unsubscribe_success_message "You have been unsubscribed from the ElixirDrops weekly digest."

  @doc """
  Processes a double-opt-in subscription request.
  """
  @spec create(conn(), params()) :: conn()
  def create(conn, params) do
    email = Map.get(params, "email")
    confirm_url_fun = fn token -> url(~p"/subscribe/confirm/#{token}") end

    case Newsletter.subscribe(email, conn.remote_ip, confirm_url_fun) do
      {:ok, :accepted} ->
        render_status(conn, :ok, "Newsletter subscription", @subscribe_message)

      {:error, :disabled} ->
        conn
        |> put_status(:not_found)
        |> put_root_layout(html: false)
        |> put_view(html: ElixirDropsWeb.ErrorHTML)
        |> render(:"404")

      {:error, :rate_limited} ->
        render_status(conn, :too_many_requests, "Too many requests", @rate_limited_message)

      {:error, %Ecto.Changeset{}} ->
        render_status(
          conn,
          :unprocessable_entity,
          "Invalid email address",
          @invalid_email_message
        )
    end
  end

  @doc """
  Renders the read-only confirmation page with a single POST button.
  """
  @spec show_confirm(conn(), params()) :: conn()
  def show_confirm(conn, %{"token" => token}) do
    case Newsletter.get_pending_by_confirm_token(token) do
      nil ->
        render_status(conn, :not_found, @invalid_link_heading, @invalid_token_message)

      _subscriber ->
        conn
        |> assign(:page_title, "Confirm subscription | ElixirDrops")
        |> assign(:token, token)
        |> render(:confirm)
    end
  end

  @doc """
  Confirms a pending subscription on POST.
  """
  @spec confirm(conn(), params()) :: conn()
  def confirm(conn, %{"token" => token}) do
    case Newsletter.confirm_subscription(token) do
      {:ok, _subscriber} ->
        render_status(conn, :ok, "Subscription confirmed", @confirm_success_message)

      {:error, _reason} ->
        render_status(conn, :not_found, @invalid_link_heading, @invalid_token_message)
    end
  end

  @doc """
  Renders the read-only unsubscribe page with a single POST button.
  """
  @spec show_unsubscribe(conn(), params()) :: conn()
  def show_unsubscribe(conn, %{"token" => token}) do
    case Newsletter.get_by_unsubscribe_token(token) do
      nil ->
        render_status(conn, :not_found, @invalid_link_heading, @invalid_token_message)

      _subscriber ->
        conn
        |> assign(:page_title, "Unsubscribe | ElixirDrops")
        |> assign(:token, token)
        |> render(:unsubscribe)
    end
  end

  @doc """
  Unsubscribes a subscriber on POST and clears stored tokens.
  """
  @spec unsubscribe(conn(), params()) :: conn()
  def unsubscribe(conn, %{"token" => token}) do
    case Newsletter.unsubscribe(token) do
      {:ok, _subscriber} ->
        render_status(conn, :ok, "Unsubscribed", @unsubscribe_success_message)

      {:error, _reason} ->
        render_status(conn, :not_found, @invalid_link_heading, @invalid_token_message)
    end
  end

  defp render_status(conn, status, heading, message) do
    conn
    |> put_status(status)
    |> assign(:heading, heading)
    |> assign(:message, message)
    |> assign(:page_title, "#{heading} | ElixirDrops")
    |> render(:status)
  end
end
