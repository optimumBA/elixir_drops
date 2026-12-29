defmodule ElixirDrops.Drops do
  @moduledoc """
  The Drops context.
  """

  import Ecto.Query

  alias Ecto.Multi
  alias ElixirDrops.Accounts.User
  alias ElixirDrops.Bookmarks.Bookmark
  alias ElixirDrops.Comments.Comment
  alias ElixirDrops.Drops.Drop
  alias ElixirDrops.Drops.ShortIdGenerator
  alias ElixirDrops.MarkdownCache
  alias ElixirDrops.RelatedDrops
  alias ElixirDrops.Repo
  alias ElixirDrops.Workers.SitemapGeneratorWorker

  require Logger

  @topic inspect(__MODULE__)

  @search_rank_fragment "ts_rank(?, websearch_to_tsquery('english', ?))"

  @type attrs :: map()
  @type changeset :: Ecto.Changeset.t()
  @type drop :: Drop.t()
  @type filters :: map()
  @type limit :: integer()
  @type metadata :: map()
  @type progress :: integer()
  @type query :: Ecto.Query.t()
  @type short_id :: String.t()
  @type status :: atom()
  @type tag :: String.t()
  @type user :: User.t()
  @type user_id :: Ecto.UUID.t()

  @doc """
  Subscribes to drops events.

  ## Examples

    iex> subscribe()
    :ok

  """
  @spec subscribe() :: :ok
  def subscribe do
    Phoenix.PubSub.subscribe(ElixirDrops.PubSub, @topic)
  end

  @doc """
  Broadcasts a message indicating that a new drop has been created.

  The message is broadcast on the `@topic` using Phoenix PubSub. Other processes that subscribe to this topic will receive the broadcast message.

  ## Parameters

    - `drop`: The drop data to be broadcast, typically a map or struct representing the newly created drop.

  ## Examples

      iex> broadcast_drop_creation(%{
      ...>   id: 1,
      ...>   title: "New Drop",
      ...>   body: "This is a new drop.",
      ...>   user_id: 1,
      ...>   short_id: "abc123"
      ...> })
      :ok

  """

  @spec broadcast_drop_creation(drop()) :: :ok
  def broadcast_drop_creation(drop) do
    Phoenix.PubSub.broadcast(
      ElixirDrops.PubSub,
      @topic,
      {
        __MODULE__,
        [:drop, :created],
        drop
      }
    )
  end

  @doc """
  Broadcasts a message indicating that a drop's screenshot generation has started.

  The message is broadcast on the `@topic` using Phoenix PubSub. Other processes that subscribe to this topic will receive the broadcast message.

  ## Parameters

    - `drop`: The drop data to be broadcast, typically a map or struct representing the drop.

  ## Examples

      iex> broadcast_drop_screenshot_started(%{
      ...>   id: 1,
      ...>   title: "New Drop",
      ...>   body: "This is a new drop.",
      ...>   user_id: 1,
      ...>   short_id: "abc123"
      ...> })
      :ok

  """
  @spec broadcast_drop_screenshot_started(drop()) :: :ok
  def broadcast_drop_screenshot_started(drop) do
    Phoenix.PubSub.broadcast(
      ElixirDrops.PubSub,
      @topic,
      {__MODULE__, [:drop, :screenshot_generation_started], drop}
    )
  end

  @doc """
  Broadcasts a message indicating the progress of a drop's screenshot generation.

  The message is broadcast on the `@topic` using Phoenix PubSub. Other processes that subscribe to this topic will receive the broadcast message.

  ## Parameters

    - `drop`: The drop data to be broadcast, typically a map or struct representing the drop.
    - `progress`: The progress of the screenshot generation, typically a number between 0 and 100.
    - `status`: The status of the screenshot generation, typically a string.

  ## Examples

      iex> broadcast_drop_screenshot_completion(
      ...>   %{
      ...>     id: 1,
      ...>     title: "New Drop",
      ...>     body: "This is a new drop.",
      ...>     user_id: 1,
      ...>     short_id: "abc123"
      ...>   },
      ...>   50,
      ...>   :pending,
      ...>   %{action: "new"}
      ...> )
      :ok

  """
  @spec broadcast_drop_screenshot_completion(map(), progress(), status(), metadata()) :: :ok
  def broadcast_drop_screenshot_completion(drop, progress, status, metadata \\ %{action: "new"}) do
    Phoenix.PubSub.broadcast(
      ElixirDrops.PubSub,
      @topic,
      {__MODULE__, [:drop, :screenshot_generation_completion], drop, progress, status, metadata}
    )
  end

  @doc """
  Lists all drops for markdown index generation.
  Preloads users but limits body field for performance.
  """
  @spec list_all_drops() :: [drop()]
  def list_all_drops do
    Drop
    |> from(order_by: [desc: :inserted_at, desc: :id])
    |> preload(:user)
    |> Repo.all()
    |> Enum.map(&truncate_body_for_index/1)
  end

  defp truncate_body_for_index(%Drop{body: body} = drop) when byte_size(body) > 500 do
    %{drop | body: binary_part(body, 0, 500)}
  end

  defp truncate_body_for_index(drop), do: drop

  @doc """
  Returns a list of drops filtered by the given filters with cursor data.

   ## Examples

      iex> list_drops(%{user_id: user_id})
      [%Drop{}, ...]

      iex> list_drops(%{older_than: %Drop{}})
      [%Drop{}, ...]

      iex> list_drops(%{newer_than: %Drop{}})
      [%Drop{}, ...]

  """
  @spec list_drops(filters(), limit()) :: [drop()]
  def list_drops(filters \\ %{}, limit \\ 10) do
    case safe_list_drops(filters, limit) do
      {:ok, results} -> results
      {:error, _reason} -> []
    end
  end

  @doc """
  Like `list_drops/2`, but reports a failed query instead of an empty list so a
  caller can tell a failed batch from the end of a collection.
  """
  @spec fetch_drops(filters(), limit()) :: {:ok, [drop()]} | {:error, atom()}
  def fetch_drops(filters, limit), do: safe_list_drops(filters, limit)

  @doc """
  Lists published Drops related to `drop` by shared tags or lexical relevance,
  ordered deterministically without padding unrelated results.
  """
  @spec list_related_drops(drop(), limit()) :: [drop()]
  def list_related_drops(drop, limit \\ 3), do: RelatedDrops.list(drop, limit)

  @doc """
  Lists the published Drops carrying a tag, newest first, with their authors.
  """
  @spec list_published_drops_by_tag(tag()) :: [drop()]
  def list_published_drops_by_tag(tag) do
    published_query()
    |> where([drop: drop], fragment("? @> ARRAY[?]::varchar[]", drop.tags, ^tag))
    |> order_by([drop: drop], desc: drop.inserted_at, desc: drop.id)
    |> preload([:user])
    |> Repo.all()
  end

  @doc """
  Lists each tag carried by at least one published Drop once, in alphabetical order.
  """
  @spec list_published_tags() :: [tag()]
  def list_published_tags do
    published_query()
    |> select([drop: drop], fragment("unnest(?)", drop.tags))
    |> distinct(true)
    |> Repo.all()
    |> Enum.sort()
  end

  # Published means the screenshot is done or the Drop needs none.
  @doc false
  @spec published_query() :: query()
  def published_query do
    where(drop_query(), ^apply_filters().(%{screenshot_status: [:completed, :skipped]}))
  end

  @doc """
  Counts the stored Drops of an author.
  """
  @spec count_user_drops(user_id()) :: non_neg_integer()
  def count_user_drops(user_id) do
    Drop
    |> where([d], d.user_id == ^user_id)
    |> Repo.aggregate(:count)
  end

  @doc """
  Fetches stored Drops by id, returned in the order of `ids`, with the same
  author and comment count as `list_drops/2`. Used to restore a previously
  loaded profile feed; ids that no longer exist are absent from the result.
  """
  @spec list_drops_by_ids([Ecto.UUID.t()]) :: [drop()]
  def list_drops_by_ids(ids) do
    positions =
      ids
      |> Enum.with_index()
      |> Map.new()

    drop_query()
    |> where([d], d.id in ^ids)
    |> merge_comment_count()
    |> preload([:user])
    |> Repo.all()
    |> Enum.sort_by(&Map.fetch!(positions, &1.id))
  end

  @doc """
  Lists the Drops an account has saved, most recently saved first (ties broken by
  the bookmark id), as `fetch_drops/2` does: with author and comment count, in one
  bounded set of queries however many bookmarks the account has.

  Every returned Drop is `bookmarked` and carries its save position
  (`bookmarked_at`, `bookmark_id`); pass the last one of a batch as `older_than`
  to get the next batch.
  """
  @spec list_bookmarked_drops(user_id(), limit(), drop() | nil) :: [drop()]
  def list_bookmarked_drops(user_id, limit, older_than \\ nil) do
    query =
      from(drop in Drop,
        as: :drop,
        join: b in Bookmark,
        as: :bookmark,
        on: b.drop_id == drop.id,
        where: b.user_id == ^user_id,
        order_by: [desc: b.inserted_at, desc: b.id],
        limit: ^limit
      )

    query
    |> maybe_bookmarked_before(older_than)
    |> select_merge([bookmark: b], %{
      bookmarked: true,
      bookmarked_at: b.inserted_at,
      bookmark_id: b.id
    })
    |> merge_comment_count()
    |> preload([:user])
    |> Repo.all()
  end

  defp maybe_bookmarked_before(query, nil), do: query

  defp maybe_bookmarked_before(query, %Drop{bookmarked_at: at, bookmark_id: id}) do
    where(
      query,
      [bookmark: b],
      b.inserted_at < ^at or (b.inserted_at == ^at and b.id < ^id)
    )
  end

  defp safe_list_drops(filters, limit) do
    search_filters =
      case Map.get(filters, :search) do
        nil ->
          %{}

        search_query ->
          %{search: search_query}
      end

    other_filters = Map.delete(filters, :search)
    filter_query = apply_filters()

    query =
      drop_query()
      |> where(^filter_query.(search_filters))
      |> where(^filter_query.(other_filters))
      |> limit(^limit)
      |> merge_comment_count()
      |> preload([:user])

    result =
      query
      |> apply_search_ordering(filters[:search])
      |> Repo.all()

    {:ok, result}
  rescue
    DBConnection.OwnershipError ->
      # Database sandbox not ready yet - return error
      {:error, :db_ownership_error}

    DBConnection.ConnectionError ->
      # Database connection issues - return error
      {:error, :db_connection_error}
  end

  defp drop_query do
    from drop in Drop, as: :drop
  end

  defp apply_search_ordering(query, search_query)
       when is_binary(search_query) and search_query != "" do
    query
    |> select_merge([drop: drop], %{
      relevance_rank:
        fragment(
          @search_rank_fragment,
          drop.search_vector,
          ^search_query
        )
    })
    |> order_by(
      [drop: drop],
      desc:
        fragment(
          @search_rank_fragment,
          drop.search_vector,
          ^search_query
        ),
      desc: drop.inserted_at,
      desc: drop.id
    )
  end

  defp apply_search_ordering(query, _no_search) do
    order_by(query, [d], {:desc, d.inserted_at})
  end

  defp apply_filters do
    fn filters ->
      Enum.reduce(filters, dynamic(true), &apply_filter/2)
    end
  end

  defp apply_filter({:drop_id, drop_id}, dynamic) do
    dynamic([drop: drop], ^dynamic and drop.id == ^drop_id)
  end

  defp apply_filter({:newer_than, drop}, dynamic) do
    dynamic([drop: drop], ^dynamic and drop.inserted_at > ^drop.inserted_at)
  end

  defp apply_filter({:older_than, drop}, dynamic) do
    dynamic([drop: drop], ^dynamic and drop.inserted_at < ^drop.inserted_at)
  end

  defp apply_filter({:screenshot_status, status}, dynamic) do
    dynamic([drop: drop], ^dynamic and drop.screenshot["status"] in ^status)
  end

  defp apply_filter({:short_id, short_id}, dynamic) do
    dynamic([drop: drop], ^dynamic and drop.short_id == ^short_id)
  end

  defp apply_filter({:user_id, user_id}, dynamic) do
    dynamic([drop: drop], ^dynamic and drop.user_id == ^user_id)
  end

  defp apply_filter({:search, query}, dynamic) when is_binary(query) and query != "" do
    # Use PostgreSQL websearch_to_tsquery for better search experience
    # websearch_to_tsquery handles phrases, AND/OR operators naturally
    dynamic(
      [drop: drop],
      ^dynamic and fragment("? @@ websearch_to_tsquery('english', ?)", drop.search_vector, ^query)
    )
  end

  defp apply_filter({:search, _search}, dynamic), do: dynamic

  defp apply_filter({:search_after, {rank, inserted_at, id, search_query}}, dynamic)
       when is_number(rank) and is_binary(search_query) and search_query != "" do
    dynamic(
      [drop: drop],
      ^dynamic and
        (fragment(@search_rank_fragment, drop.search_vector, ^search_query) < ^rank or
           (fragment(@search_rank_fragment, drop.search_vector, ^search_query) == ^rank and
              (drop.inserted_at < ^inserted_at or
                 (drop.inserted_at == ^inserted_at and drop.id < ^id))))
    )
  end

  defp apply_filter(_other, dynamic), do: dynamic

  @doc """
  Gets a single drop given filters.

  ## Examples

      iex> get_drop(%{drop_id: drop_id, user_id: user_id})
      %Drop{}

      iex> get_drop(%{drop_id: drop_id, user_id: user_id})
      nil

  """
  @spec get_drop(filters()) :: drop() | nil
  def get_drop(filters) do
    filter_query = apply_filters()

    drop_query()
    |> where(^filter_query.(filters))
    |> preload([:user])
    |> merge_comment_count()
    |> Repo.one()
  end

  @doc """
  Retrieves a single drop based on its short ID string.

  Returns `nil` if no drop is found with the given string.

  ## Examples

      iex> get_drop_by_short_id("vPfoDMdY")
      %Drop{}

      iex> get_drop_by_short_id("non_existent")
      nil

  """
  @spec get_drop_by_short_id(short_id()) :: drop() | nil
  def get_drop_by_short_id(short_id) do
    case safe_get_drop_by_short_id(short_id) do
      {:ok, result} -> result
      {:error, _reason} -> nil
    end
  end

  defp safe_get_drop_by_short_id(short_id) do
    result =
      drop_query()
      |> where([d], d.short_id == ^short_id)
      |> preload([:user])
      |> merge_comment_count()
      |> Repo.one()

    {:ok, result}
  rescue
    DBConnection.OwnershipError ->
      # Database sandbox not ready yet - return error
      {:error, :db_ownership_error}

    DBConnection.ConnectionError ->
      # Database connection issues - return error
      {:error, :db_connection_error}
  end

  defp merge_comment_count(query) do
    select_merge(query, [d], %{
      comment_count:
        subquery(
          from(c in Comment,
            where: c.drop_id == parent_as(:drop).id,
            select: count(c.id)
          )
        )
    })
  end

  @doc """
  Creates a new drop.

  Returns `{:ok, drop}` if the drop is successfully created, or `{:error, changeset}` if there are validation errors.

  ## Examples

      iex> create_drop(%Drop{}, %User{}, %{
      ...>   title: "drop",
      ...>   description: "A sample drop",
      ...>   short_id: "123abc"
      ...> })
      {:ok, %Drop{}}

      iex> create_drop(%Drop{}, %User{}, %{title: nil})
      {:error, %Ecto.Changeset{}}

  """
  @spec create_drop(drop(), user(), attrs()) :: {:ok, drop()} | {:error, changeset()}
  def create_drop(%Drop{} = _drop, %User{} = user, attrs \\ %{}) do
    prepared_attrs = prepare_drop_attrs(attrs)
    changeset = build_drop_changeset(prepared_attrs, user)

    case Repo.insert(changeset) do
      {:ok, drop} -> handle_create_success(drop)
      {:error, error} -> handle_create_error(error, user, prepared_attrs)
    end
  end

  defp prepare_drop_attrs(attrs) do
    short_id = ShortIdGenerator.generate()

    attrs
    |> Map.put(:short_id, short_id)
    |> Enum.into(%{}, fn {k, v} -> {to_string(k), v} end)
  end

  defp build_drop_changeset(attrs, user) do
    %Drop{}
    |> Drop.changeset(attrs)
    |> Ecto.Changeset.put_change(:user_id, user.id)
  end

  defp handle_create_success(drop) do
    drop = Repo.preload(drop, [:user])
    :ok = broadcast_drop_creation(drop)
    :ok = invalidate_markdown_cache()
    :ok = invalidate_drop_cache(drop.short_id)
    {:ok, drop}
  end

  defp handle_create_error(%Ecto.Changeset{} = changeset, user, attrs) do
    if changeset.errors[:short_id] do
      # Generate a new short_id and retry
      create_drop(%Drop{}, user, Map.delete(attrs, :short_id))
    else
      {:error, changeset}
    end
  end

  defp handle_create_error(error, _user, _attrs) do
    # Handle other error types
    Logger.error("Unexpected error in create_drop: #{inspect(error)}")
    {:error, error}
  end

  @doc """
  Updates a drop.

  ### Examples

      iex> update_drop(%Drop{}, %User{}, %{
      ...>   title: "Example drop",
      ...>   description: "A sample drop",
      ...>   short_id: "123abc"
      ...> })
      {:ok, %Drop{}}

      iex> update_drop(%Drop{}, %User{}, %{title: nil})
      {:error, %Ecto.Changeset{}}

  """
  @spec update_drop(drop(), user(), attrs()) :: {:ok, drop()} | {:error, changeset()}
  def update_drop(%Drop{} = drop, %User{} = user, attrs \\ %{}) do
    result =
      drop
      |> Drop.changeset(attrs)
      |> Ecto.Changeset.put_assoc(:user, user)
      |> Repo.insert_or_update()

    case result do
      {:ok, updated_drop} ->
        :ok = invalidate_markdown_cache()
        :ok = invalidate_drop_cache(updated_drop.short_id)
        {:ok, updated_drop}

      error ->
        error
    end
  end

  @spec delete_drop(drop()) :: {:ok, drop()} | {:error, changeset()}
  def delete_drop(%Drop{} = drop) do
    multi =
      Multi.new()
      |> Multi.delete(:drop, drop, stale_error_field: :id)
      |> Oban.insert(:sitemap, SitemapGeneratorWorker.new(%{"drop_id" => drop.id}))

    case Repo.transaction(multi) do
      {:ok, %{drop: deleted_drop}} ->
        :ok = invalidate_markdown_cache()
        :ok = invalidate_drop_cache(deleted_drop.short_id)
        {:ok, deleted_drop}

      {:error, _step, reason, _changes} ->
        {:error, reason}
    end
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking drop changes.

  ## Examples

      iex> change_drop(drop)
      %Ecto.Changeset{data: %Drop{}}

  """
  @spec change_drop(drop(), attrs()) :: changeset()
  def change_drop(%Drop{} = drop, attrs \\ %{}) do
    Drop.changeset(drop, attrs)
  end

  @doc """
  Invalidates the markdown cache.
  Should be called when drops are created, updated, or deleted.
  """
  @spec invalidate_markdown_cache() :: :ok
  def invalidate_markdown_cache do
    # Clear the formatted markdown cache
    MarkdownCache.clear_all()
  end

  @doc """
  Invalidates the drop cache for a specific short_id.
  Should be called when a specific drop is updated or deleted.
  """
  @spec invalidate_drop_cache(short_id()) :: :ok
  def invalidate_drop_cache(short_id) do
    # Clear the formatted markdown cache for this specific drop
    MarkdownCache.clear_drop(short_id)
  end
end
