defmodule ElixirDropsWeb.NewsletterComponents do
  @moduledoc """
  Reusable UI components for newsletter subscriptions.
  """

  use ElixirDropsWeb, :html

  alias ElixirDrops.Newsletter

  @type params :: map()
  @type rendered :: Phoenix.LiveView.Rendered.t()

  @doc """
  Renders a compact zero-login newsletter subscription form when subscriptions are enabled.
  """
  attr :id, :string, default: "newsletter-subscribe-form"
  attr :class, :string, default: nil

  @spec subscribe_form(params()) :: rendered()
  def subscribe_form(assigns) do
    assigns = assign(assigns, :enabled?, Newsletter.enabled?())

    ~H"""
    <section
      :if={@enabled?}
      id={@id}
      aria-label="Newsletter subscription"
      class={[
        "rounded-lg border border-[#e8e6ee] bg-[#EFE8F9]/40 p-4 sm:p-5",
        @class
      ]}
    >
      <h2 class="mb-3 text-base font-medium text-[#252525]">ElixirDrops weekly digest</h2>
      <form
        id={"#{@id}-form"}
        action={~p"/subscribe"}
        method="post"
        class="flex flex-col gap-3 sm:flex-row sm:items-end"
      >
        <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
        <div class="flex-1">
          <label
            for={"#{@id}-email"}
            class="block text-sm font-medium text-[#252525]"
          >
            Email address
          </label>
          <input
            id={"#{@id}-email"}
            type="email"
            name="email"
            required
            autocomplete="email"
            placeholder="you@example.com"
            class="mt-1.5 block w-full rounded-lg border border-[#d6d3e2] bg-white px-3 py-2 text-sm text-[#252525] placeholder:text-[#6b6b6b] focus:border-[#2F19EE] focus:outline-none focus:ring-1 focus:ring-[#2F19EE]"
          />
        </div>
        <button
          type="submit"
          class="inline-flex shrink-0 items-center justify-center rounded-lg bg-[#2F19EE] px-4 py-2 text-sm font-medium text-white hover:opacity-90 focus:outline-2 focus:outline-offset-2 focus:outline-[#2F19EE]"
        >
          Subscribe
        </button>
      </form>
    </section>
    """
  end
end
