defmodule ElixirDropsWeb.UserDropLive.FormComponent do
  @moduledoc false

  use ElixirDropsWeb, :live_component

  import Phoenix.HTML.Form

  alias ElixirDrops.Drops
  alias ElixirDrops.Workers.ScreenshotGeneratorWorker
  alias ElixirDrops.Workers.SitemapGeneratorWorker
  alias ElixirDropsWeb.CodeBlockHelper
  alias ElixirDropsWeb.DropComponents
  alias ElixirDropsWeb.Icons
  alias ElixirDropsWeb.UserDropLive.Tags

  # The form shows progress only for the Drop last saved from it.
  @impl Phoenix.LiveComponent
  def update(
        %{screenshot: %{drop_short_id: drop_short_id}},
        %{assigns: %{saved_drop_short_id: saved_drop_short_id}} = socket
      )
      when drop_short_id != saved_drop_short_id do
    {:ok, socket}
  end

  def update(%{screenshot: %{progress_value: 0}} = assigns, socket) do
    {:ok,
     socket
     |> assign(assigns)
     |> push_event("screenshot_generation_started", %{})}
  end

  def update(%{screenshot: screenshot} = assigns, socket) do
    {:ok,
     socket
     |> assign(assigns)
     |> push_event("screenshot_progress_update", %{
       drop_short_id: screenshot.drop_short_id,
       progress: screenshot.progress_value,
       status: screenshot.status,
       url: screenshot.url
     })}
  end

  def update(assigns, socket) do
    changeset = Drops.change_drop(assigns.drop)

    {:ok,
     socket
     |> maybe_assign_drop_tags(assigns.drop)
     |> assign(assigns)
     |> assign_new(:tag_suggestions, fn -> Drops.list_published_tags() end)
     |> assign_new(:saved_drop_short_id, fn -> nil end)
     |> assign_new(:screenshot, fn ->
       %{
         drop_short_id: "",
         progress_value: 0,
         status: :skipped,
         url: nil
       }
     end)
     |> assign_form(changeset)}
  end

  # The browser sends this a moment after the completion, so another Drop may
  # have been saved from the form in the meantime.
  @impl Phoenix.LiveComponent
  def handle_event(
        "progress_animation_complete",
        %{"drop_short_id" => drop_short_id} = params,
        %{assigns: %{saved_drop_short_id: drop_short_id}} = socket
      ) do
    {:noreply,
     assign(socket, :screenshot, %{
       drop_short_id: drop_short_id,
       progress_value: 100,
       status: :completed,
       url: params["url"]
     })}
  end

  def handle_event("progress_animation_complete", _params, socket) do
    {:noreply, socket}
  end

  def handle_event("validate", %{"drop" => drop_params}, socket) do
    changeset =
      socket.assigns.drop
      |> Drops.change_drop(drop_params)
      |> Map.put(:action, :validate)

    {:noreply, assign_form(socket, changeset)}
  end

  # Sent instead of "validate" when the form is recovered after a reconnect: the
  # new process knows only the stored tags, the form still holds the edited ones.
  def handle_event("recover", %{"drop" => drop_params}, socket) do
    socket = Tags.assign_tags(socket, Map.get(drop_params, "tags", []))

    handle_event("validate", %{"drop" => drop_params}, socket)
  end

  def handle_event("add_tags", %{"tags" => text}, socket) do
    {:noreply, Tags.add_tags(socket, text)}
  end

  def handle_event("remove_tag", %{"tag" => tag}, socket) do
    {:noreply, Tags.assign_tags(socket, List.delete(socket.assigns.tags, tag))}
  end

  def handle_event("save", %{"drop" => drop_params}, socket) do
    socket = maybe_commit_typed_tags(socket, Map.get(drop_params, "tag_input", ""))
    screenshot = get_screenshot(socket.assigns.live_action, drop_params, socket.assigns.drop)

    updated_params =
      Map.merge(drop_params, %{"screenshot" => screenshot, "tags" => socket.assigns.tags})

    case create_or_update_drop(socket, socket.assigns.live_action, updated_params) do
      {:ok, drop} -> handle_save_success(socket, drop)
      {:error, error} -> handle_save_error(socket, error)
    end
  end

  defp handle_save_success(socket, %{screenshot: %{status: :pending}} = drop) do
    enqueue_seo_screenshot_creation(
      drop,
      socket.assigns.live_action
    )

    changeset = Drops.change_drop(drop)

    # The started broadcast is already in this process's mailbox; it is handled
    # after this callback returns, so the saved Drop is known by then.
    {:noreply,
     socket
     |> assign(:saved_drop_short_id, drop.short_id)
     |> assign_form(changeset)}
  end

  defp handle_save_success(socket, drop) do
    enqueue_sitemap_generation(drop)
    {:noreply, push_navigate(socket, to: ~p"/d/#{drop.short_id}/#{drop.slug}")}
  end

  defp handle_save_error(socket, %Ecto.Changeset{} = changeset) do
    {:noreply, assign_form(socket, changeset)}
  end

  defp create_or_update_drop(
         %{assigns: %{drop: drop, current_user: user}} = _socket,
         :edit,
         drop_params
       ) do
    Drops.update_drop(
      drop,
      user,
      drop_params
    )
  end

  defp create_or_update_drop(
         %{assigns: %{drop: drop, current_user: user}} = _socket,
         :new,
         drop_params
       ) do
    Drops.create_drop(
      drop,
      user,
      drop_params
    )
  end

  # A re-render for the same Drop keeps the tags the author has edited so far.
  defp maybe_assign_drop_tags(%{assigns: %{drop: %{id: id}}} = socket, %{id: id}), do: socket
  defp maybe_assign_drop_tags(socket, drop), do: Tags.assign_tags(socket, drop.tags)

  # Text still in the tags field when the author saves counts as typed tags.
  defp maybe_commit_typed_tags(socket, ""), do: socket

  defp maybe_commit_typed_tags(socket, text) do
    socket
    |> Tags.add_tags(text)
    |> push_event("tag_input_committed", %{})
  end

  defp assign_form(socket, changeset) do
    assign(socket, :form, to_form(changeset))
  end

  defp get_screenshot(:edit, drop_params, drop) do
    case CodeBlockHelper.compare_code_blocks(drop.body, drop_params["body"]) do
      :ok ->
        %{
          internal_url: nil,
          meta_url: nil,
          status: :pending
        }

      {:cancel, "No code block found"} ->
        %{
          internal_url: nil,
          meta_url: nil,
          status: :skipped
        }

      {:cancel, "Code block unchanged"} ->
        %{
          internal_url: drop.screenshot.internal_url,
          meta_url: drop.screenshot.meta_url,
          status: :completed
        }

      {:cancel, _other_reason} ->
        %{
          internal_url: nil,
          meta_url: nil,
          status: :skipped
        }
    end
  end

  defp get_screenshot(:new, drop_params, _old_drop) do
    if CodeBlockHelper.has_code_block?(drop_params["body"]) do
      %{
        internal_url: nil,
        meta_url: nil,
        status: :pending
      }
    else
      %{
        internal_url: nil,
        meta_url: nil,
        status: :skipped
      }
    end
  end

  defp enqueue_seo_screenshot_creation(drop, action) do
    Drops.broadcast_drop_screenshot_started(drop)

    %{"drop_id" => drop.id, "action" => action}
    |> ScreenshotGeneratorWorker.new()
    |> Oban.insert()
  end

  defp enqueue_sitemap_generation(drop) do
    %{"drop_id" => drop.id}
    |> SitemapGeneratorWorker.new()
    |> Oban.insert()
  end
end
