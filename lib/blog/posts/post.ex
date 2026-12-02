defmodule Blog.Posts.Post do
  use Ecto.Schema
  import Ecto.Changeset

  alias __MODULE__
  alias Blog.Discussions.Comment

  @type t :: %__MODULE__{
          id: integer() | nil,
          slug: String.t() | nil,
          title: String.t() | nil,
          body: String.t() | nil,
          comments: list(Comment.t()) | Ecto.Association.NotLoaded.t(),
          published_at: DateTime.t() | nil,
          inserted_at: NaiveDateTime.t() | nil,
          updated_at: NaiveDateTime.t() | nil
        }

  schema "posts" do
    field :slug, :string
    field :title, :string
    field :body, :string
    has_many :comments, Comment
    field :published_at, :utc_datetime

    timestamps()
  end

  # The special post behind /about. A leading dot marks it as hidden from the
  # posts, the way a forge treats a .profile repository.
  @about_slug ".about"

  @doc "The slug of the special post that /about shows."
  @spec about_slug() :: String.t()
  def about_slug, do: @about_slug

  @doc "Whether `post` is the special about post rather than a blog post."
  @spec about?(t()) :: boolean()
  def about?(%Post{slug: slug}), do: slug == @about_slug

  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(%Post{} = post, attrs) do
    post
    |> cast(attrs, [:title, :body, :slug, :published_at])
    |> put_slug()
    |> validate_required([:title, :body, :slug])
    |> validate_slug(post)
    |> unique_constraint(:slug)
  end

  # Slugs are lowercase words joined by hyphens, as slugify/1 makes them.
  # .about is the one exception, and it can't be moved: no post becomes
  # .about, and .about never becomes a post.
  defp validate_slug(changeset, %Post{slug: @about_slug}) do
    validate_change(changeset, :slug, fn :slug, _slug ->
      [slug: "can't change on the about page"]
    end)
  end

  # A published post's slug is its public URL: links, feeds and search
  # engines point at it. The slug stays editable until then (drafts and
  # scheduled posts), and again after unpublishing.
  defp validate_slug(changeset, %Post{published_at: %DateTime{} = at}) do
    if DateTime.compare(at, DateTime.utc_now()) == :gt do
      validate_slug_format(changeset)
    else
      validate_change(changeset, :slug, fn :slug, _slug ->
        [slug: "can't change once the post is published"]
      end)
    end
  end

  defp validate_slug(changeset, _post), do: validate_slug_format(changeset)

  defp validate_slug_format(changeset) do
    validate_format(changeset, :slug, ~r/^[a-z0-9]+(-[a-z0-9]+)*$/,
      message: "use lowercase letters, digits and single hyphens"
    )
  end

  @spec slugify(String.t()) :: String.t()
  defp slugify(title) do
    title
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/, "-")
    |> String.trim("-")
  end

  @spec put_slug(Ecto.Changeset.t()) :: Ecto.Changeset.t()
  defp put_slug(changeset) do
    case {get_field(changeset, :title), get_field(changeset, :slug)} do
      {nil, _slug} -> changeset
      {title, nil} -> put_change(changeset, :slug, slugify(title))
      {_title, _slug} -> changeset
    end
  end
end
