defmodule Blog.Posts.TagsTest do
  use Blog.DataCase

  alias Blog.Posts

  defp post!(attrs) do
    {:ok, post} =
      %{"title" => "Post #{System.unique_integer([:positive])}", "body" => "Body."}
      |> Map.merge(attrs)
      |> Posts.create_post()

    post
  end

  defp published, do: DateTime.utc_now() |> DateTime.add(-60) |> DateTime.truncate(:second)

  defp names(post), do: Enum.map(post.tags, & &1.name)

  test "saves normalized tags, in name order" do
    post = post!(%{"tag_list" => "Phoenix, Live View, phoenix"})

    assert names(Posts.get_post!(post.id)) == ["live-view", "phoenix"]
    assert Posts.get_post!(post.id).tag_list == "live-view, phoenix"
  end

  test "posts share one tag per name" do
    post!(%{"tag_list" => "elixir"})
    post!(%{"tag_list" => "Elixir"})

    assert Repo.aggregate(Blog.Posts.Tag, :count) == 1
  end

  test "updating replaces the tags, and an empty list removes them" do
    post = post!(%{"tag_list" => "a, b"})

    {:ok, post} = Posts.update_post(post, %{"tag_list" => "b, c"})
    assert names(Posts.get_post!(post.id)) == ["b", "c"]

    {:ok, post} = Posts.update_post(post, %{"tag_list" => ""})
    assert names(Posts.get_post!(post.id)) == []
  end

  test "an update without tag_list keeps the tags" do
    post = post!(%{"tag_list" => "keep"})

    {:ok, _post} = Posts.update_post(post, %{"title" => "Renamed"})
    assert names(Posts.get_post!(post.id)) == ["keep"]
  end

  test "limits how many tags and how long each is" do
    assert {:error, changeset} =
             Posts.create_post(%{
               "title" => "T",
               "body" => "B",
               "tag_list" => "a,b,c,d,e,f,g,h,i"
             })

    assert %{tag_list: ["use at most 8 tags"]} = errors_on(changeset)

    long = String.duplicate("x", 33)

    assert {:error, changeset} =
             Posts.create_post(%{"title" => "T", "body" => "B", "tag_list" => long})

    assert %{tag_list: [message]} = errors_on(changeset)
    assert message =~ long
  end

  test "filters lists and searches by tag" do
    tagged = post!(%{"title" => "Tagged", "tag_list" => "otp", "published_at" => published()})
    post!(%{"title" => "Untagged", "published_at" => published()})

    assert [%{id: id}] = Posts.list_posts(tag: "otp")
    assert id == tagged.id
    assert [%{id: ^id}] = Posts.search_posts("Tag", tag: "otp")
    assert Posts.list_posts(tag: "missing") == []
  end

  test "counts tags on visible posts only" do
    post!(%{"tag_list" => "shared", "published_at" => published()})
    post!(%{"tag_list" => "shared, secret"})

    assert Posts.list_tags() == [{"shared", 1}]
    assert Posts.list_tags(drafts?: true) == [{"secret", 1}, {"shared", 2}]
  end
end
