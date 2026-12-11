defmodule Blog.DemoSeedsTest do
  # Keeps priv/repo/demo_seeds.exs working as the schema and contexts change.
  use Blog.DataCase, async: false

  import ExUnit.CaptureIO

  alias Blog.Accounts.User
  alias Blog.Discussions.Comment
  alias Blog.Discussions.Reaction
  alias Blog.Posts
  alias Blog.Posts.Post

  @path Path.expand("../../priv/repo/demo_seeds.exs", __DIR__)

  defp seed, do: capture_io(fn -> Code.eval_file(@path) end)

  defp counts do
    for schema <- [Post, Comment, Reaction, User], into: %{} do
      {schema, Repo.aggregate(schema, :count)}
    end
  end

  test "seeds posts, members, discussions and reactions" do
    seed()

    published = Posts.list_published_posts()
    assert length(published) >= 10
    assert Repo.get_by!(User, username: "austin").admin
    assert Repo.aggregate(Comment, :count) > 30
    assert Repo.aggregate(Reaction, :count) > 100

    # One draft and one scheduled post, neither public.
    titles = Enum.map(published, & &1.title)
    refute "Soft-Deleting Comments Without Breaking Threads" in titles
    refute "A Table of Contents That Fits the Budget" in titles
  end

  test "fills a blank about page with placeholder text and publishes it" do
    seed()

    about = Posts.get_about()
    assert about.body =~ "Lorem ipsum"
    assert about.published_at
  end

  test "leaves a written about page alone" do
    {:ok, _} = Posts.update_post(Posts.get_about(drafts?: true), %{body: "Written by hand."})
    seed()

    assert Posts.get_about(drafts?: true).body == "Written by hand."
  end

  test "comments are dated after their post and never in the future" do
    seed()
    now = NaiveDateTime.utc_now()

    for comment <- Repo.all(Comment) |> Repo.preload(:post) do
      posted = DateTime.to_naive(comment.post.published_at)
      assert NaiveDateTime.compare(comment.inserted_at, posted) == :gt
      assert NaiveDateTime.compare(comment.inserted_at, now) == :lt
    end
  end

  test "running it again adds nothing" do
    seed()
    before = counts()
    seed()
    assert counts() == before
  end
end
