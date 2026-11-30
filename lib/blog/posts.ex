defmodule Blog.Posts do
  import Ecto.Query

  alias Blog.Repo
  alias Blog.Posts.Post

  def get_post!(id) do
    Repo.get!(Post, id)
  end

  @doc """
  Every post. Drafts and scheduled posts are left out unless `drafts?: true`,
  which only an admin's view should ask for.
  """
  def list_posts(opts \\ []) do
    posts_only() |> maybe_drafts(opts) |> Repo.all()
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
  Posts whose title contains `term`. Takes `drafts?` like `list_posts/1`.
  """
  def search_posts(term, opts \\ []) do
    query =
      from p in posts_only(),
        where: like(p.title, ^"%#{term}%"),
        order_by: [desc: p.inserted_at]

    query |> maybe_drafts(opts) |> Repo.all()
  end

  @doc """
  The post with `slug`. A draft or scheduled post raises
  `Ecto.NoResultsError` (a 404) unless `drafts?: true`.
  """
  def get_post_by_slug!(slug, opts \\ []) do
    posts_only() |> maybe_drafts(opts) |> Repo.get_by!(slug: slug)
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
    %Post{}
    |> Post.changeset(attrs)
    |> Repo.insert()
  end

  def update_post(%Post{} = post, attrs) do
    post
    |> Post.changeset(attrs)
    |> Repo.update()
  end

  def delete_post(%Post{} = post) do
    Repo.delete(post)
  end

  def change_post(%Post{} = post, attrs \\ %{}) do
    Post.changeset(post, attrs)
  end
end
