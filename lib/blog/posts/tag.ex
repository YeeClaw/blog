defmodule Blog.Posts.Tag do
  @moduledoc """
  A free-form label on posts. Names are normalized on the way in, so
  "Elixir", " elixir" and "ELIXIR" are one tag, and "Live View" is
  `live-view`.
  """
  use Ecto.Schema

  @type t :: %__MODULE__{id: integer() | nil, name: String.t() | nil}

  schema "tags" do
    field :name, :string
    many_to_many :posts, Blog.Posts.Post, join_through: "posts_tags"
  end

  @max_length 32
  @max_per_post 8

  @doc "The longest a tag's name can be."
  def max_length, do: @max_length

  @doc "The most tags one post can have."
  def max_per_post, do: @max_per_post

  @doc """
  Splits a comma-separated list into normalized, unique tag names, in the
  order they were first written. Empty entries are dropped.

      iex> Blog.Posts.Tag.parse_list("Elixir, live view,, ELIXIR")
      ["elixir", "live-view"]
  """
  @spec parse_list(String.t() | nil) :: [String.t()]
  def parse_list(nil), do: []

  def parse_list(list) when is_binary(list) do
    list
    |> String.split(",")
    |> Enum.map(&normalize/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.uniq()
  end

  @doc """
  One tag's normalized name: lowercase, spaces and underscores become
  hyphens, anything outside `a-z`, `0-9` and `-` is dropped, and hyphens
  never repeat or sit at either end.
  """
  @spec normalize(String.t()) :: String.t()
  def normalize(name) do
    name
    |> String.trim()
    |> String.downcase()
    |> String.replace(~r/[\s_]+/u, "-")
    |> String.replace(~r/[^a-z0-9-]/, "")
    |> String.replace(~r/-+/, "-")
    |> String.trim("-")
  end
end
