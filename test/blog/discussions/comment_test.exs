defmodule Blog.Discussions.CommentTest do
  use Blog.DataCase

  alias Blog.Discussions.Comment

  @valid_attrs %{"author" => "Ada", "body" => "Great post!"}

  describe "changeset/2" do
    test "is valid with an author and a body" do
      assert Comment.changeset(%Comment{}, @valid_attrs).valid?
    end

    test "requires a body, treating whitespace as blank" do
      changeset = Comment.changeset(%Comment{}, %{"author" => "ada", "body" => "\n\t "})

      assert %{body: ["can't be blank"]} = errors_on(changeset)
    end

    test "leaves a blank name blank until saved, then posts as anonymous" do
      changeset = Comment.changeset(%Comment{}, %{"author" => "   ", "body" => "Hi."})

      assert changeset.valid?
      assert Ecto.Changeset.get_field(changeset, :author) in [nil, ""]

      assert changeset |> Comment.put_default_author() |> Ecto.Changeset.get_field(:author) ==
               "anonymous"
    end

    test "caps author at 50 characters and body at 3000" do
      attrs = %{"author" => String.duplicate("a", 51), "body" => String.duplicate("a", 3001)}

      assert %{
               author: ["should be at most 50 character(s)"],
               body: ["should be at most 3000 character(s)"]
             } = errors_on(Comment.changeset(%Comment{}, attrs))
    end
  end
end
