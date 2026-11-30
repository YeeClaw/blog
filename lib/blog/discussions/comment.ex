defmodule Blog.Discussions.Comment do
  use Ecto.Schema
  import Ecto.Changeset

  alias __MODULE__
  alias Blog.Accounts.User
  alias Blog.Posts.Post

  @type t :: %__MODULE__{
          id: integer() | nil,
          post: Post.t() | Ecto.Association.NotLoaded.t() | nil,
          post_id: integer() | nil,
          parent_id: integer() | nil,
          user_id: integer() | nil,
          author: String.t() | nil,
          body: String.t() | nil,
          inserted_at: NaiveDateTime.t() | nil,
          updated_at: NaiveDateTime.t() | nil
        }

  schema "comments" do
    belongs_to :post, Post
    belongs_to :parent, Comment
    belongs_to :user, User
    field :author, :string
    field :body, :string

    timestamps()
  end

  @default_author "anonymous"

  @doc "The name a comment shows when its writer leaves the name blank."
  @spec default_author() :: String.t()
  def default_author, do: @default_author

  @doc """
  A comment from someone who isn't signed in. The name is optional: left
  blank, the comment is posted as "anonymous".
  """
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(%Comment{} = comment, attrs) do
    comment
    |> cast(attrs, [:author, :body])
    |> update_change(:author, &String.trim/1)
    |> validate_required([:body])
    |> validate_length(:author, max: 50)
    |> validate_length(:body, max: 3000)
    |> assoc_constraint(:post)
  end

  @doc """
  Fills in `default_author/0` when no name was given. Applied just before
  saving, so a blank form field stays blank rather than reading "anonymous".
  """
  @spec put_default_author(Ecto.Changeset.t()) :: Ecto.Changeset.t()
  def put_default_author(changeset) do
    case get_field(changeset, :author) do
      blank when blank in [nil, ""] -> put_change(changeset, :author, @default_author)
      _ -> changeset
    end
  end

  @doc """
  A comment from a signed-in user. Its author is their username, set on the
  struct by the caller with `user_id`; only the body comes from the form.
  """
  @spec user_changeset(t(), map()) :: Ecto.Changeset.t()
  def user_changeset(%Comment{} = comment, attrs) do
    comment
    |> cast(attrs, [:body])
    |> validate_required([:author, :user_id, :body])
    |> validate_length(:body, max: 3000)
    |> assoc_constraint(:post)
  end
end
