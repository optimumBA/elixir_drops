defmodule ElixirDropsWeb.UserDropLive.Tags do
  @moduledoc """
  The tag editor of the Drop form: its markup and the list of tags it holds.

  Entries that break the rules stay in the list, so that the author sees them and
  the save is refused.
  """

  use ElixirDropsWeb, :html

  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.DropTags

  @type assigns :: map()
  @type rendered :: Phoenix.LiveView.Rendered.t()
  @type socket :: Phoenix.LiveView.Socket.t()
  @type tag :: DropTags.tag()

  @doc """
  Replaces the list of tags and assigns the errors saving it would give.
  """
  @spec assign_tags(socket(), [tag()]) :: socket()
  def assign_tags(socket, tags) do
    tags = DropTags.normalize(tags)
    changeset = Drop.changeset(%Drop{}, %{tags: tags})
    errors = for {:tags, error} <- changeset.errors, do: translate_error(error)

    socket
    |> Phoenix.Component.assign(:tags, tags)
    |> Phoenix.Component.assign(:tag_errors, errors)
  end

  @doc """
  Appends the tags typed as comma-separated text.
  """
  @spec add_tags(socket(), tag()) :: socket()
  def add_tags(socket, text) do
    assign_tags(socket, socket.assigns.tags ++ String.split(text, ","))
  end

  attr :errors, :list, required: true
  attr :suggestions, :list, required: true
  attr :tags, :list, required: true
  attr :target, :any, required: true

  @spec tag_editor(assigns()) :: rendered()
  def tag_editor(assigns) do
    ~H"""
    <div class="mb-6">
      <.custom_label for="drop-tags-input">Tags</.custom_label>
      <ul :if={@tags != []} id="drop-tag-list" class="flex flex-wrap gap-2 py-2">
        <li
          :for={tag <- @tags}
          class="flex items-center gap-1 rounded-full bg-[#eae8fd] py-0.5 pl-3 pr-1 text-xs font-medium text-[#4F42D2]"
        >
          <span class="break-all">{tag}</span>
          <input type="hidden" name="drop[tags][]" value={tag} />
          <button
            type="button"
            class="h-6 w-6 rounded-full text-base leading-none hover:bg-[#dfdbfc] focus:outline-none focus-visible:ring-2 focus-visible:ring-[#5947F1]"
            aria-label={"Remove tag #{tag}"}
            phx-click="remove_tag"
            phx-value-tag={tag}
            phx-target={@target}
          >
            &times;
          </button>
        </li>
      </ul>
      <%!-- Only the browser holds the text not yet entered; a patch would erase it. --%>
      <input
        type="text"
        id="drop-tags-input"
        phx-update="ignore"
        name="drop[tag_input]"
        list="drop-tag-suggestions"
        autocomplete="off"
        autocapitalize="none"
        placeholder="Add a topic, e.g. phoenix"
        class="remove-outline focus:ring-0 text-sm placeholder:text-inherit border-t-0 border-x-0 border-b-2 border-b-[#cfcfcf] focus:border-b-[#7d6ff4] w-full"
        aria-describedby="drop-tags-help drop-tags-errors"
        phx-hook="TagInput"
        phx-target={@target}
      />
      <datalist id="drop-tag-suggestions">
        <option :for={tag <- @suggestions -- @tags} value={tag}></option>
      </datalist>
      <p id="drop-tags-help" class="pt-2 text-xs">
        Up to 5 tags. Press Enter or type a comma to add one.
      </p>
      <div id="drop-tags-errors" role="alert">
        <.custom_error :for={message <- @errors}>{message}</.custom_error>
      </div>
    </div>
    """
  end
end
