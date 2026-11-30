defmodule Blog.Discussions do
  import Ecto.Query

  alias Blog.Repo
  alias Blog.Discussions.Comment
  alias Blog.Discussions.Reaction
  alias Blog.Posts.Post

  @typedoc """
  A comment with its replies, as `build_threads/1` returns it. `reply_count`
  counts every reply below the comment, not only the direct ones.
  """
  @type thread :: %{
          id: integer(),
          comment: Comment.t(),
          children: [thread()],
          reply_count: non_neg_integer()
        }

  @typedoc """
  Reactions on one post or comment: each kind used at least once, with its
  count and whether the given reader is one of them.
  """
  @type reaction_count :: %{kind: Reaction.kind(), count: pos_integer(), mine?: boolean()}

  @doc """
  Subscribes the caller to discussion activity on `post`:

    * `{:comment_created, %Comment{}}` for each new comment or reply
    * `{:reactions_changed, comment_id}` when reactions change, where
      `comment_id` is `nil` for reactions on the post itself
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

  defp broadcast({:ok, {_change, post_id, comment_id}} = result) do
    Phoenix.PubSub.broadcast(Blog.PubSub, topic(post_id), {:reactions_changed, comment_id})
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

  @doc """
  Creates a reply to `parent`, which must be a comment on `post`.
  """
  @spec create_reply(Post.t(), Comment.t(), map()) ::
          {:ok, Comment.t()} | {:error, Ecto.Changeset.t()}
  def create_reply(%Post{id: post_id} = post, %Comment{post_id: post_id} = parent, attrs) do
    # parent_id is set here, never cast, so a reader can't attach a reply to a
    # comment on another post.
    %Comment{post_id: post.id, parent_id: parent.id}
    |> Comment.changeset(attrs)
    |> Repo.insert()
    |> broadcast()
  end

  @doc """
  Arranges `comments` (as `list_comments/1` returns them, oldest first) into
  threads: the top-level comments, each with its replies nested below it.
  Siblings keep their oldest-first order.
  """
  @spec build_threads([Comment.t()]) :: [thread()]
  def build_threads(comments) do
    by_parent = Enum.group_by(comments, & &1.parent_id)
    build_level(by_parent, nil)
  end

  defp build_level(by_parent, parent_id) do
    by_parent
    |> Map.get(parent_id, [])
    |> Enum.map(fn comment ->
      children = build_level(by_parent, comment.id)

      %{
        id: comment.id,
        comment: comment,
        children: children,
        reply_count: Enum.reduce(children, 0, &(&1.reply_count + 1 + &2))
      }
    end)
  end

  @doc """
  Finds the thread rooted at the comment with `id`, at any depth.
  """
  @spec find_thread([thread()], integer()) :: thread() | nil
  def find_thread(threads, id) do
    Enum.find_value(threads, fn
      %{id: ^id} = thread -> thread
      %{children: children} -> find_thread(children, id)
    end)
  end

  @doc """
  Finds which of `threads` contains the comment with `id`, at any depth.
  """
  @spec top_thread_of([thread()], integer()) :: thread() | nil
  def top_thread_of(threads, id) do
    Enum.find(threads, &find_thread([&1], id))
  end

  @doc """
  Adds `reactor_id`'s reaction of `kind` to `target` (the post, or a comment
  on it), or removes it if they already reacted that way.

  Returns `{:ok, {:added | :removed, post_id, comment_id}}`, where
  `comment_id` is `nil` for a reaction on the post.
  """
  @spec toggle_reaction(Post.t() | Comment.t(), String.t(), Reaction.kind()) ::
          {:ok, {:added | :removed, integer(), integer() | nil}}
  def toggle_reaction(target, reactor_id, kind)
      when kind in [:thumbs_up, :idea, :heart, :laugh, :confused] do
    {post_id, comment_id} =
      case target do
        %Post{id: id} -> {id, nil}
        %Comment{id: id, post_id: post_id} -> {post_id, id}
      end

    existing =
      from r in Reaction,
        where: r.post_id == ^post_id and r.reactor_id == ^reactor_id and r.kind == ^kind

    existing =
      if comment_id,
        do: where(existing, [r], r.comment_id == ^comment_id),
        else: where(existing, [r], is_nil(r.comment_id))

    change =
      case Repo.delete_all(existing) do
        {0, _} ->
          # Two quick taps can race to insert; the unique index keeps one.
          Repo.insert!(
            %Reaction{
              post_id: post_id,
              comment_id: comment_id,
              reactor_id: reactor_id,
              kind: kind
            },
            on_conflict: :nothing
          )

          :added

        {_, _} ->
          :removed
      end

    broadcast({:ok, {change, post_id, comment_id}})
  end

  @doc """
  Counts the reactions across `post`'s discussion, keyed by comment id, with
  the post's own reactions under `nil`. Kinds come in `Reaction.kinds/0`
  order, and kinds nobody used are left out.
  """
  @spec reaction_counts(Post.t(), String.t() | nil) :: %{
          (integer() | nil) => [reaction_count()]
        }
  def reaction_counts(%Post{} = post, reactor_id) do
    query =
      from r in Reaction,
        where: r.post_id == ^post.id,
        group_by: [r.comment_id, r.kind],
        select: {r.comment_id, r.kind, count(r.id), max(r.reactor_id == ^(reactor_id || ""))}

    order = Reaction.kinds() |> Enum.with_index() |> Map.new()

    query
    |> Repo.all()
    |> Enum.group_by(&elem(&1, 0), fn {_, kind, count, mine} ->
      %{kind: kind, count: count, mine?: mine in [1, true]}
    end)
    |> Map.new(fn {target, counts} -> {target, Enum.sort_by(counts, &order[&1.kind])} end)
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
