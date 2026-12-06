defmodule Blog.Posts do
  import Ecto.Query

  alias Blog.Repo
  alias Blog.Posts.Post
  alias Blog.Posts.Tag

  @doc "The post with `id`, its tags loaded and `tag_list` filled for the editor."
  def get_post!(id) do
    Post |> Repo.get!(id) |> Repo.preload(tags: tags_by_name()) |> put_tag_list()
  end

  @doc """
  Every post, with its tags. Drafts and scheduled posts are left out unless
  `drafts?: true`, which only an admin's view should ask for. `tag: name`
  keeps only the posts with that tag.
  """
  def list_posts(opts \\ []) do
    posts_only()
    |> maybe_drafts(opts)
    |> maybe_tag(opts)
    |> preload(tags: ^tags_by_name())
    |> Repo.all()
  end

  @doc """
  Posts readers can see, newest first: drafts and scheduled posts are left
  out.
  """
  def list_published_posts() do
    posts_only()
    |> where_published()
    |> order_by(desc: :published_at)
    |> Repo.all()
  end

  @doc """
  Where a post stands: `:draft` with no `published_at`, `:scheduled` while
  it's in the future, `:published` once it has passed.
  """
  @spec status(Post.t(), DateTime.t()) :: :draft | :scheduled | :published
  def status(post, now \\ DateTime.utc_now())
  def status(%Post{published_at: nil}, _now), do: :draft

  def status(%Post{published_at: at}, now) do
    if DateTime.compare(at, now) == :gt, do: :scheduled, else: :published
  end

  @doc """
  Posts whose title contains `term`. Takes `drafts?` and `tag` like
  `list_posts/1`.
  """
  def search_posts(term, opts \\ []) do
    query =
      from p in posts_only(),
        where: like(p.title, ^"%#{term}%"),
        order_by: [desc: p.inserted_at]

    query |> maybe_drafts(opts) |> maybe_tag(opts) |> preload(tags: ^tags_by_name()) |> Repo.all()
  end

  @doc """
  Every tag on a visible post, by name, with how many visible posts carry it.
  Takes `drafts?` like `list_posts/1`, so a tag only on drafts stays hidden
  from readers.
  """
  @spec list_tags(keyword()) :: [{String.t(), pos_integer()}]
  def list_tags(opts \\ []) do
    visible = posts_only() |> maybe_drafts(opts)

    from(t in Tag,
      join: pt in "posts_tags",
      on: pt.tag_id == t.id,
      join: p in subquery(visible),
      on: p.id == pt.post_id,
      group_by: t.name,
      order_by: t.name,
      select: {t.name, count(p.id)}
    )
    |> Repo.all()
  end

  @doc """
  The post with `slug`. A draft or scheduled post raises
  `Ecto.NoResultsError` (a 404) unless `drafts?: true`.
  """
  def get_post_by_slug!(slug, opts \\ []) do
    posts_only()
    |> maybe_drafts(opts)
    |> preload(tags: ^tags_by_name())
    |> Repo.get_by!(slug: slug)
  end

  @doc """
  The special post behind /about (slug `.about`), or `nil`. Readers only get
  it once it's published and written; `drafts?: true` (for admins) returns it
  whatever its state, so there is always something to edit.
  """
  @spec get_about(keyword()) :: Post.t() | nil
  def get_about(opts \\ []) do
    query = from(p in Post, where: p.slug == ^Post.about_slug())

    if Keyword.get(opts, :drafts?, false),
      do: Repo.one(query),
      else: query |> where([p], p.body != "") |> where_published() |> Repo.one()
  end

  # Blog posts, without the special .about post, which is a page rather than
  # a post: it never appears in lists, search, feeds or /posts/:slug.
  defp posts_only, do: from(p in Post, where: p.slug != ^Post.about_slug())

  defp maybe_tag(query, opts) do
    case Keyword.get(opts, :tag) do
      nil ->
        query

      name ->
        tagged =
          from pt in "posts_tags",
            join: t in Tag,
            on: t.id == pt.tag_id,
            where: t.name == ^name,
            select: pt.post_id

        where(query, [p], p.id in subquery(tagged))
    end
  end

  defp maybe_drafts(query, opts) do
    if Keyword.get(opts, :drafts?, false), do: query, else: where_published(query)
  end

  # A scheduled post appears once its time comes, with no job to flip it:
  # every reader-facing query compares published_at with the clock.
  # SQLite compares the stored ISO 8601 text, so the clock is cut to whole
  # seconds to match how published_at is stored.
  defp where_published(query) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    where(query, [p], not is_nil(p.published_at) and p.published_at <= ^now)
  end

  def create_post(attrs \\ %{}) do
    %Post{tags: []}
    |> Post.changeset(attrs)
    |> put_tags()
    |> Repo.insert()
  end

  def update_post(%Post{} = post, attrs) do
    post
    |> Repo.preload(:tags)
    |> Post.changeset(attrs)
    |> put_tags()
    |> Repo.update()
  end

  # The editor sends tags as one comma-separated field (tag_list). On a
  # valid change, each name is found or created and the post's tags are
  # replaced with them. Creating tags before the post saves can leave one
  # unused if the save then fails, which list_tags/1 never shows.
  defp put_tags(%Ecto.Changeset{valid?: true} = changeset) do
    case Ecto.Changeset.fetch_change(changeset, :tag_list) do
      {:ok, list} ->
        Ecto.Changeset.put_assoc(changeset, :tags, find_or_create_tags(Tag.parse_list(list)))

      :error ->
        changeset
    end
  end

  defp put_tags(changeset), do: changeset

  defp find_or_create_tags([]), do: []

  defp find_or_create_tags(names) do
    Repo.insert_all(Tag, Enum.map(names, &%{name: &1}),
      on_conflict: :nothing,
      conflict_target: :name
    )

    Repo.all(from t in Tag, where: t.name in ^names, order_by: t.name)
  end

  defp tags_by_name, do: from(t in Tag, order_by: t.name)

  # Tags show in the editor as the list it would save, in name order.
  defp put_tag_list(%Post{tags: tags} = post) do
    %{post | tag_list: Enum.map_join(tags, ", ", & &1.name)}
  end

  def delete_post(%Post{} = post) do
    Repo.delete(post)
  end

  def change_post(%Post{} = post, attrs \\ %{}) do
    Post.changeset(post, attrs)
  end
end
