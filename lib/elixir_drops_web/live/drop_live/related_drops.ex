defmodule ElixirDropsWeb.DropLive.RelatedDrops do
  @moduledoc """
  Renders the Related Drops section on Drop detail pages.
  """

  use ElixirDropsWeb, :html

  alias ElixirDropsWeb.DropComponents

  @type assigns :: map()
  @type rendered :: Phoenix.LiveView.Rendered.t()

  attr :related_drops, :list, default: []

  @spec section(assigns()) :: rendered()
  def section(assigns) do
    ~H"""
    <section
      :if={@related_drops != []}
      id="related-drops"
      aria-labelledby="related-drops-heading"
      class="mb-8 pt-6 border-t border-gray-200"
    >
      <h2 id="related-drops-heading" class="text-xl font-medium text-[#252525] mb-4">
        Related Drops
      </h2>
      <ul class="grid grid-cols-1 md:grid-cols-3 gap-4">
        <li
          :for={related <- @related_drops}
          class="rounded-xl border border-gray-200 bg-white p-4 flex flex-col justify-between gap-3"
        >
          <div>
            <h3 class="text-base font-medium leading-snug text-[#252525]">
              <a
                href={~p"/d/#{related.short_id}/#{related.slug}"}
                class="text-[#252525] hover:text-[#5947F1] hover:underline focus:outline-none focus-visible:ring-2 focus-visible:ring-[#5947F1] focus-visible:ring-offset-2 rounded"
              >
                {DropComponents.render_title(related.title)}
              </a>
            </h3>
            <p class="mt-2 text-sm text-[#4F4F4F] leading-relaxed">
              {DropComponents.preview_text(related.body)}
            </p>
          </div>
          <p :if={related.user} class="text-xs text-[#6b6b6b]">
            {related.user.github_username}
          </p>
        </li>
      </ul>
    </section>
    """
  end
end
