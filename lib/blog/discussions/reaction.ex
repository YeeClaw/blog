defmodule Blog.Discussions.Reaction do
  @moduledoc """
  One browser's emoji reaction to a post, or to a comment on it.

  `reactor_id` is a random id kept in the reader's signed session cookie. It
  stops casual double-reacting, not a determined reader: clearing cookies
  gives a new id. The counts are a soft signal and are treated as one.
  """
  use Ecto.Schema

  alias Blog.Discussions.Comment
  alias Blog.Posts.Post

  @kinds [:thumbs_up, :idea, :heart, :laugh, :confused]

  @type kind :: :thumbs_up | :idea | :heart | :laugh | :confused
  @type t :: %__MODULE__{
          id: integer() | nil,
          post_id: integer() | nil,
          comment_id: integer() | nil,
          reactor_id: String.t() | nil,
          kind: kind() | nil,
          inserted_at: NaiveDateTime.t() | nil
        }

  schema "reactions" do
    belongs_to :post, Post
    belongs_to :comment, Comment
    field :reactor_id, :string
    field :kind, Ecto.Enum, values: @kinds

    timestamps(updated_at: false)
  end

  @doc "Every reaction kind, in display order."
  @spec kinds() :: [kind()]
  def kinds, do: @kinds
end
