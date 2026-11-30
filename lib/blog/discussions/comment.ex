defmodule Blog.Discussions.Comment do
  use Ecto.Schema
  import Ecto.Changeset

  alias __MODULE__
  alias Blog.Posts.Post

  @type t :: %__MODULE__{
          id: integer() | nil,
          post: Post.t() | Ecto.Association.NotLoaded.t() | nil,
          post_id: integer() | nil,
          parent_id: integer() | nil,
          author: String.t() | nil,
          body: String.t() | nil,
          inserted_at: NaiveDateTime.t() | nil,
          updated_at: NaiveDateTime.t() | nil
        }

  schema "comments" do
    belongs_to :post, Post
    belongs_to :parent, Comment
    field :author, :string
    field :body, :string

    timestamps()
  end

  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(%Comment{} = comment, attrs) do
    comment
    |> cast(attrs, [:author, :body])
    |> validate_required([:author, :body])
    |> validate_length(:author, max: 50)
    |> validate_length(:body, max: 3000)
    |> assoc_constraint(:post)
  end
end
