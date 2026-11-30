defmodule Blog.Discussions do
  import Ecto.Query

  alias Blog.Repo
  alias Blog.Discussions.Comment
  alias Blog.Posts.Post

  @doc """
  Subscribes the caller to new comments on `post`. Each one arrives as
  `{:comment_created, %Comment{}}`.
  """
  @spec subscribe(Post.t()) :: :ok | {:error, term()}
  def subscribe(%Post{} = post) do
    Phoenix.PubSub.subscribe(Blog.PubSub, topic(post.id))
  end

  defp topic(post_id), do: "post:#{post_id}:comments"

  defp broadcast({:ok, %Comment{} = comment} = result) do
    Phoenix.PubSub.broadcast(Blog.PubSub, topic(comment.post_id), {:comment_created, comment})
    result
  end

  defp broadcast(result), do: result

  @spec get_comment!(integer() | String.t()) :: Comment.t()
  def get_comment!(id) do
    Repo.get!(Comment, id)
  end

  @spec list_comments(Post.t()) :: [Comment.t()]
  def list_comments(%Post{} = post) do
    query =
      from c in Comment,
        where: c.post_id == ^post.id,
        order_by: [asc: c.inserted_at, asc: c.id]

    Repo.all(query)
  end

  @spec create_comment(Post.t(), map()) :: {:ok, Comment.t()} | {:error, Ecto.Changeset.t()}
  def create_comment(%Post{} = post, attrs) do
    Ecto.build_assoc(post, :comments)
    |> Comment.changeset(attrs)
    |> Repo.insert()
    |> broadcast()
  end

  @spec update_comment(Comment.t(), map()) :: {:ok, Comment.t()} | {:error, Ecto.Changeset.t()}
  def update_comment(%Comment{} = comment, attrs) do
    comment
    |> Comment.changeset(attrs)
    |> Repo.update()
  end

  # In the future, it'd make sense to have a `remove_comment/1` function that soft deletes. This
  # would of course also require a migration; this is for another time.
  @spec delete_comment(Comment.t()) :: {:ok, Comment.t()} | {:error, Ecto.Changeset.t()}
  def delete_comment(%Comment{} = comment) do
    Repo.delete(comment)
  end

  @spec change_comment(Comment.t(), map()) :: Ecto.Changeset.t()
  def change_comment(%Comment{} = comment, attrs \\ %{}) do
    Comment.changeset(comment, attrs)
  end
end
