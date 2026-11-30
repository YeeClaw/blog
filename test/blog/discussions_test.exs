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

  defp reply_fixture(post, parent, attrs \\ %{}) do
    {:ok, reply} = Discussions.create_reply(post, parent, Map.merge(@valid_attrs, attrs))
    reply
  end

  describe "create_reply/3" do
    test "attaches the reply to its parent and post" do
      post = post_fixture()
      parent = comment_fixture(post)

      assert {:ok, reply} = Discussions.create_reply(post, parent, @valid_attrs)
      assert reply.parent_id == parent.id
      assert reply.post_id == post.id
    end

    test "ignores a parent_id supplied in the attrs" do
      post = post_fixture()
      parent = comment_fixture(post)
      other = comment_fixture(post)

      {:ok, reply} =
        Discussions.create_reply(post, parent, Map.put(@valid_attrs, "parent_id", other.id))

      assert reply.parent_id == parent.id
    end

    test "refuses a parent from another post" do
      post = post_fixture()
      foreign = comment_fixture(post_fixture("Another Post"))

      assert_raise FunctionClauseError, fn ->
        Discussions.create_reply(post, foreign, @valid_attrs)
      end
    end

    test "broadcasts the reply" do
      post = post_fixture()
      parent = comment_fixture(post)
      Discussions.subscribe(post)

      reply = reply_fixture(post, parent)
      assert_receive {:comment_created, ^reply}
    end

    test "deleting a comment deletes its replies" do
      post = post_fixture()
      parent = comment_fixture(post)
      reply = reply_fixture(post, parent)

      {:ok, _} = Discussions.delete_comment(parent)
      assert_raise Ecto.NoResultsError, fn -> Discussions.get_comment!(reply.id) end
    end
  end

  describe "build_threads/1" do
    test "nests replies under their parents and counts every reply below" do
      post = post_fixture()
      a = comment_fixture(post, %{"body" => "a"})
      a1 = reply_fixture(post, a, %{"body" => "a1"})
      _a1x = reply_fixture(post, a1, %{"body" => "a1x"})
      _a2 = reply_fixture(post, a, %{"body" => "a2"})
      b = comment_fixture(post, %{"body" => "b"})

      threads = post |> Discussions.list_comments() |> Discussions.build_threads()

      assert [%{id: a_id, reply_count: 3, children: [first, second]}, %{id: b_id, children: []}] =
               threads

      assert {a_id, b_id} == {a.id, b.id}
      assert first.comment.body == "a1"
      assert first.reply_count == 1
      assert [%{comment: %{body: "a1x"}, children: []}] = first.children
      assert second.comment.body == "a2"
    end

    test "find_thread/2 and top_thread_of/2 reach any depth" do
      post = post_fixture()
      a = comment_fixture(post)
      a1 = reply_fixture(post, a)
      deep = reply_fixture(post, a1)
      _b = comment_fixture(post)

      threads = post |> Discussions.list_comments() |> Discussions.build_threads()

      assert Discussions.find_thread(threads, a1.id).id == a1.id
      assert Discussions.top_thread_of(threads, deep.id).id == a.id
      assert Discussions.find_thread(threads, -1) == nil
    end
  end

  describe "toggle_reaction/3 and reaction_counts/2" do
    test "adds, counts and removes reactions per browser" do
      post = post_fixture()
      comment = comment_fixture(post)

      assert {:ok, {:added, _, nil}} = Discussions.toggle_reaction(post, "me", :heart)
      assert {:ok, {:added, _, _}} = Discussions.toggle_reaction(post, "you", :heart)
      assert {:ok, {:added, _, _}} = Discussions.toggle_reaction(post, "you", :thumbs_up)
      assert {:ok, {:added, _, cid}} = Discussions.toggle_reaction(comment, "you", :idea)
      assert cid == comment.id

      assert %{
               nil => [
                 %{kind: :thumbs_up, count: 1, mine?: false},
                 %{kind: :heart, count: 2, mine?: true}
               ],
               ^cid => [%{kind: :idea, count: 1, mine?: false}]
             } = Discussions.reaction_counts(post, "me")

      assert {:ok, {:removed, _, nil}} = Discussions.toggle_reaction(post, "me", :heart)
      assert %{nil => [_, %{kind: :heart, count: 1}]} = Discussions.reaction_counts(post, "me")
    end

    test "a post reaction and a comment reaction of the same kind are separate" do
      post = post_fixture()
      comment = comment_fixture(post)

      {:ok, _} = Discussions.toggle_reaction(post, "me", :laugh)
      {:ok, _} = Discussions.toggle_reaction(comment, "me", :laugh)

      counts = Discussions.reaction_counts(post, "me")
      assert [%{kind: :laugh, mine?: true}] = counts[nil]
      assert [%{kind: :laugh, mine?: true}] = counts[comment.id]
    end

    test "counts with no reader mark nothing as mine" do
      post = post_fixture()
      {:ok, _} = Discussions.toggle_reaction(post, "me", :laugh)

      assert %{nil => [%{mine?: false}]} = Discussions.reaction_counts(post, nil)
    end

    test "broadcasts each change" do
      post = post_fixture()
      comment = comment_fixture(post)
      Discussions.subscribe(post)

      {:ok, _} = Discussions.toggle_reaction(comment, "me", :confused)
      assert_receive {:reactions_changed, comment_id}
      assert comment_id == comment.id

      {:ok, _} = Discussions.toggle_reaction(post, "me", :confused)
      assert_receive {:reactions_changed, nil}
    end
  end

  describe "rate limits" do
    defp rate_key, do: "reader-#{System.unique_integer([:positive])}"

    test "allow five comments a minute per key, replies included" do
      post = post_fixture()
      key = rate_key()
      root = comment_fixture(post)

      for _ <- 1..4, do: {:ok, _} = Discussions.create_comment(post, @valid_attrs, rate_key: key)
      assert {:ok, _} = Discussions.create_reply(post, root, @valid_attrs, rate_key: key)

      assert {:error, {:rate_limited, retry_ms}} =
               Discussions.create_comment(post, @valid_attrs, rate_key: key)

      assert retry_ms in 1..:timer.minutes(1)
      assert {:ok, _} = Discussions.create_comment(post, @valid_attrs, rate_key: rate_key())
    end

    test "only count valid comments" do
      post = post_fixture()
      key = rate_key()

      for _ <- 1..10 do
        assert {:error, %Ecto.Changeset{}} =
                 Discussions.create_comment(post, %{"body" => ""}, rate_key: key)
      end

      assert {:ok, _} = Discussions.create_comment(post, @valid_attrs, rate_key: key)
    end

    test "don't apply without a key" do
      post = post_fixture()
      for _ <- 1..6, do: assert({:ok, _} = Discussions.create_comment(post, @valid_attrs))
    end

    test "allow thirty reactions a minute and broadcast nothing when refused" do
      post = post_fixture()
      key = rate_key()

      for _ <- 1..30,
          do: {:ok, _} = Discussions.toggle_reaction(post, "me", :heart, rate_key: key)

      Discussions.subscribe(post)

      assert {:error, {:rate_limited, _}} =
               Discussions.toggle_reaction(post, "me", :heart, rate_key: key)

      refute_received {:reactions_changed, _}
    end
  end

  describe "comment authors" do
    defp user_fixture(username) do
      {:ok, user} =
        Blog.Accounts.sign_in_from_claims(
          %{"sub" => "sub-" <> username, "preferred_username" => username},
          "admins"
        )

      user
    end

    test "a signed-in user's comment carries their username, whatever the form says" do
      post = post_fixture()
      user = user_fixture("austin")

      {:ok, comment} =
        Discussions.create_comment(post, %{"author" => "someone", "body" => "Hi."}, user: user)

      assert comment.author == "austin"
      assert comment.user_id == user.id
    end

    test "anonymous comments can't use a registered name" do
      post = post_fixture()
      user_fixture("austin")

      for name <- ["austin", "Austin", "  AUSTIN "] do
        assert {:error, changeset} =
                 Discussions.create_comment(post, %{"author" => name, "body" => "It's me."})

        assert [_] = errors_on(changeset).author
      end

      assert {:ok, %{user_id: nil}} =
               Discussions.create_comment(post, %{"author" => "ada", "body" => "Hi."})
    end

    test "replies follow the same rules" do
      post = post_fixture()
      root = comment_fixture(post)
      user = user_fixture("austin")

      assert {:error, _} =
               Discussions.create_reply(post, root, %{"author" => "austin", "body" => "x"})

      assert {:ok, %{author: "austin"}} =
               Discussions.create_reply(post, root, %{"body" => "x"}, user: user)
    end
  end
end
