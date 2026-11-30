defmodule Blog.PostsTest do
  use Blog.DataCase, async: true

  alias Blog.Posts

  defp post_fixture(title, published_at) do
    {:ok, post} =
      Posts.create_post(%{"title" => title, "body" => "Body.", "published_at" => published_at})

    post
  end

  defp from_now(seconds),
    do: DateTime.utc_now() |> DateTime.add(seconds) |> DateTime.truncate(:second)

  setup do
    %{
      draft: post_fixture("Draft", nil),
      scheduled: post_fixture("Scheduled", from_now(3600)),
      published: post_fixture("Published", from_now(-3600))
    }
  end

  test "status/2 tells drafts, scheduled and published posts apart", ctx do
    assert Posts.status(ctx.draft) == :draft
    assert Posts.status(ctx.scheduled) == :scheduled
    assert Posts.status(ctx.published) == :published
    assert Posts.status(ctx.scheduled, from_now(7200)) == :published
  end

  test "readers' lists leave out drafts and scheduled posts", %{published: published} do
    assert [%{id: id}] = Posts.list_posts()
    assert id == published.id
    assert [%{id: ^id}] = Posts.list_published_posts()
    assert [%{id: ^id}] = Posts.search_posts("")
  end

  test "drafts?: true includes everything" do
    assert length(Posts.list_posts(drafts?: true)) == 3
  end

  test "a scheduled post 404s until its time", %{scheduled: scheduled} do
    assert_raise Ecto.NoResultsError, fn -> Posts.get_post_by_slug!(scheduled.slug) end
    assert Posts.get_post_by_slug!(scheduled.slug, drafts?: true).id == scheduled.id
  end

  test "a post scheduled a moment ago is already out" do
    just_now = post_fixture("Just Now", from_now(-1))
    assert Posts.get_post_by_slug!(just_now.slug).id == just_now.id
  end
end
