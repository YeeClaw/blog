defmodule Blog.AboutPostTest do
  # Not async: every test here writes the one seeded .about row, and SQLite
  # allows one writer at a time, so concurrent tests fail with "Database busy".
  use Blog.DataCase, async: false

  alias Blog.Posts
  alias Blog.Posts.Post

  # The seed migration creates .about as an empty draft in every database,
  # the test database included.
  defp about, do: Repo.get_by!(Post, slug: ".about")

  defp publish_about(body) do
    {:ok, about} =
      Posts.update_post(about(), %{"body" => body, "published_at" => ~U[2025-01-01 00:00:00Z]})

    about
  end

  test "exists as an empty draft from the start" do
    assert %Post{body: "", published_at: nil} = about()
  end

  test "is never one of the posts, even for admins" do
    publish_about("I write about Elixir.")

    refute Enum.any?(Posts.list_posts(drafts?: true), &Post.about?/1)
    refute Enum.any?(Posts.list_published_posts(), &Post.about?/1)
    refute Enum.any?(Posts.search_posts("about", drafts?: true), &Post.about?/1)
    assert_raise Ecto.NoResultsError, fn -> Posts.get_post_by_slug!(".about", drafts?: true) end
  end

  describe "get_about/1" do
    test "gives readers nothing until it's written and published" do
      assert Posts.get_about() == nil

      {:ok, _} = Posts.update_post(about(), %{"body" => "Written, not published."})
      assert Posts.get_about() == nil

      publish_about("Out now.")
      assert %Post{body: "Out now."} = Posts.get_about()
    end

    test "gives admins the post in any state" do
      assert %Post{body: ""} = Posts.get_about(drafts?: true)
    end
  end

  describe "slugs" do
    test "must be lowercase words joined by hyphens" do
      for bad <- ["Has Caps", "two--hyphens", "-lead", "trail-", "dot.ted", ".hidden"] do
        changeset = Posts.change_post(%Post{}, %{"title" => "T", "body" => "B", "slug" => bad})
        assert %{slug: [_]} = errors_on(changeset), "expected #{inspect(bad)} to be refused"
      end

      assert Posts.change_post(%Post{}, %{"title" => "T", "body" => "B", "slug" => "ok-2"}).valid?
    end

    test "no post can become .about" do
      {:ok, post} = Posts.create_post(%{"title" => "Mine", "body" => "B"})
      assert {:error, changeset} = Posts.update_post(post, %{"slug" => ".about"})
      assert %{slug: [_]} = errors_on(changeset)
    end

    test "lock once the post is published" do
      {:ok, post} =
        Posts.create_post(%{
          "title" => "Live",
          "body" => "B",
          "published_at" => ~U[2025-01-01 00:00:00Z]
        })

      assert {:error, changeset} = Posts.update_post(post, %{"slug" => "renamed"})
      assert %{slug: ["can't change once the post is published"]} = errors_on(changeset)

      # Unpublishing unlocks it.
      {:ok, draft} = Posts.update_post(post, %{"published_at" => nil})
      assert {:ok, %{slug: "renamed"}} = Posts.update_post(draft, %{"slug" => "renamed"})
    end

    test "stay editable on drafts and scheduled posts" do
      {:ok, draft} = Posts.create_post(%{"title" => "Draft", "body" => "B"})
      assert {:ok, %{slug: "new-draft"}} = Posts.update_post(draft, %{"slug" => "new-draft"})

      {:ok, scheduled} =
        Posts.create_post(%{
          "title" => "Later",
          "body" => "B",
          "published_at" => ~U[2099-01-01 00:00:00Z]
        })

      assert {:ok, %{slug: "much-later"}} =
               Posts.update_post(scheduled, %{"slug" => "much-later"})
    end

    test ".about can't be renamed" do
      assert {:error, changeset} = Posts.update_post(about(), %{"slug" => "about"})
      assert %{slug: ["can't change on the about page"]} = errors_on(changeset)
    end
  end
end
