defmodule Blog.DiscussionsTest do
  use Blog.DataCase

  alias Blog.Discussions
  alias Blog.Discussions.Comment
  alias Blog.Posts

  @valid_attrs %{"author" => "Ada", "body" => "Great post!"}

  defp post_fixture(title \\ "A Post") do
    {:ok, post} = Posts.create_post(%{"title" => title, "body" => "Body"})
    post
  end

  defp comment_fixture(post, attrs \\ %{}) do
    {:ok, comment} = Discussions.create_comment(post, Map.merge(@valid_attrs, attrs))
    comment
  end

  describe "create_comment/2" do
    test "attaches the comment to the given post" do
      post = post_fixture()

      assert {:ok, %Comment{} = comment} = Discussions.create_comment(post, @valid_attrs)
      assert comment.post_id == post.id
    end

    test "ignores a post_id supplied in the attrs" do
      post = post_fixture()
      other_post = post_fixture("Another Post")

      {:ok, comment} =
        Discussions.create_comment(post, Map.put(@valid_attrs, "post_id", other_post.id))

      assert comment.post_id == post.id
    end

    # SQLite reports a foreign key failure without naming the constraint
    # (ecto_sqlite3 gives `foreign_key: nil`), so `assoc_constraint(:post)`
    # can't match it and Ecto raises instead of returning an error changeset.
    test "raises when the post no longer exists" do
      post = post_fixture()
      {:ok, _} = Posts.delete_post(post)

      assert_raise Ecto.ConstraintError, fn ->
        Discussions.create_comment(post, @valid_attrs)
      end
    end
  end

  describe "subscribe/1" do
    test "delivers new comments on that post only" do
      post = post_fixture()
      other = post_fixture("Another Post")
      :ok = Discussions.subscribe(post)

      comment = comment_fixture(post)
      _elsewhere = comment_fixture(other)

      assert_receive {:comment_created, %Comment{id: id}}
      assert id == comment.id
      refute_receive {:comment_created, _}
    end

    test "sends nothing when the comment is invalid" do
      post = post_fixture()
      :ok = Discussions.subscribe(post)

      {:error, _} = Discussions.create_comment(post, %{"author" => "", "body" => ""})

      refute_receive {:comment_created, _}
    end
  end

  describe "list_comments/1" do
    # Timestamps have one-second precision, so the older comment is backdated
    # explicitly. It is inserted second, so id order alone would fail this test.
    test "returns comments ordered oldest first" do
      post = post_fixture()
      newer = comment_fixture(post, %{"body" => "Newer"})
      older = comment_fixture(post, %{"body" => "Older"})

      hour_ago = NaiveDateTime.add(NaiveDateTime.utc_now(:second), -3600)
      Repo.update_all(from(c in Comment, where: c.id == ^older.id), set: [inserted_at: hour_ago])

      assert [%Comment{id: first}, %Comment{id: second}] = Discussions.list_comments(post)
      assert {first, second} == {older.id, newer.id}
    end

    test "returns only the given post's comments" do
      post = post_fixture()
      comment = comment_fixture(post)
      _other = comment_fixture(post_fixture("Another Post"))

      assert [%Comment{id: id}] = Discussions.list_comments(post)
      assert id == comment.id
    end
  end

  describe "get_comment!/1" do
    test "accepts a string id, as LiveView params arrive" do
      comment = comment_fixture(post_fixture())

      assert Discussions.get_comment!(to_string(comment.id)).id == comment.id
    end
  end

  describe "update_comment/2" do
    test "leaves the comment unchanged when the update is invalid" do
      comment = comment_fixture(post_fixture())

      assert {:error, _changeset} = Discussions.update_comment(comment, %{"body" => ""})
      assert Discussions.get_comment!(comment.id).body == "Great post!"
    end
  end

  describe "delete_comment/1" do
    test "removes the comment" do
      comment = comment_fixture(post_fixture())

      assert {:ok, _} = Discussions.delete_comment(comment)
      assert_raise Ecto.NoResultsError, fn -> Discussions.get_comment!(comment.id) end
    end

    test "comments are removed when their post is deleted" do
      post = post_fixture()
      comment = comment_fixture(post)

      {:ok, _} = Posts.delete_post(post)

      assert_raise Ecto.NoResultsError, fn -> Discussions.get_comment!(comment.id) end
    end
  end
end
