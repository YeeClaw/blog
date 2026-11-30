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

  @doc """
  A comment from someone who isn't signed in: they type the name it shows.
  """
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(%Comment{} = comment, attrs) do
    comment
    |> cast(attrs, [:author, :body])
    |> update_change(:author, &String.trim/1)
    |> validate_required([:author, :body])
    |> validate_length(:author, max: 50)
    |> validate_length(:body, max: 3000)
    |> assoc_constraint(:post)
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
