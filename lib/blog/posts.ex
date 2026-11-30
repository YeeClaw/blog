defmodule Blog.Posts do
  import Ecto.Query

  alias Blog.Repo
  alias Blog.Posts.Post

  def get_post!(id) do
    Repo.get!(Post, id)
  end

  @doc """
  Every post. Drafts (no `published_at`) are left out unless `drafts?: true`,
  which only an admin's view should ask for.
  """
  def list_posts(opts \\ []) do
    Post |> maybe_drafts(opts) |> Repo.all()
  end

  @doc """
  Posts with a `published_at`, newest first. Drafts are left out.
  """
  def list_published_posts() do
    query =
      from p in Post,
        where: not is_nil(p.published_at),
        order_by: [desc: p.published_at]

    Repo.all(query)
  end

  @doc """
  Posts whose title contains `term`. Takes `drafts?` like `list_posts/1`.
  """
  def search_posts(term, opts \\ []) do
    query =
      from p in Post,
        where: like(p.title, ^"%#{term}%"),
        order_by: [desc: p.inserted_at]

    query |> maybe_drafts(opts) |> Repo.all()
  end

  @doc """
  The post with `slug`. A draft raises `Ecto.NoResultsError` (a 404) unless
  `drafts?: true`.
  """
  def get_post_by_slug!(slug, opts \\ []) do
    Post |> maybe_drafts(opts) |> Repo.get_by!(slug: slug)
  end

  defp maybe_drafts(query, opts) do
    if Keyword.get(opts, :drafts?, false),
      do: query,
      else: where(query, [p], not is_nil(p.published_at))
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
