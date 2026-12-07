defmodule BlogWeb.PostLive.EditorTest do
  use BlogWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Blog.Posts

  describe "access" do
    test "sends anonymous readers home", %{conn: conn} do
      assert {:error, {:redirect, %{to: "/", flash: %{"error" => _}}}} =
               live(conn, ~p"/posts/new")
    end

    test "sends signed-in users who aren't admins home", %{conn: conn} do
      {:ok, post} = Posts.create_post(%{"title" => "Mine", "body" => "Body."})
      conn = sign_in(conn, user_fixture())

      assert {:error, {:redirect, %{to: "/"}}} = live(conn, ~p"/posts/new")
      assert {:error, {:redirect, %{to: "/"}}} = live(conn, ~p"/posts/#{post.id}/edit")
    end
  end

  describe "new post" do
    setup :sign_in_admin

    test "renders the form with a slug preview", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/posts/new")

      assert has_element?(view, "#post-form")
      assert has_element?(view, "#slug-preview")
      refute has_element?(view, "#view-post")
    end

    test "previews the slug generated from the title", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/posts/new")

      view
      |> form("#post-form", post: %{title: "My First Post"})
      |> render_change()

      assert has_element?(view, "#slug-preview", "/posts/my-first-post")
    end

    test "shows a validation error for a blank title", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/posts/new")

      view
      |> form("#post-form", post: %{title: ""})
      |> render_change()

      assert has_element?(view, "#post-form", "can't be blank")
    end

    test "creates the post and navigates to its edit page", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/posts/new")

      result =
        view
        |> form("#post-form", post: %{title: "My New Post", body: "Hello world!"})
        |> render_submit()

      {:ok, edit_view, _html} = follow_redirect(result, conn)

      assert has_element?(edit_view, "#post_title[value='My New Post']")
    end

    test "shows an error when the slug is already taken", %{conn: conn} do
      Posts.create_post(%{title: "Hello World!", body: "Hello!"})

      {:ok, view, _html} = live(conn, ~p"/posts/new")

      view
      |> form("#post-form", post: %{title: "Hello World!", body: "Hello again!"})
      |> render_submit()

      assert has_element?(view, "#slug-preview", "has already been taken")
    end
  end

  describe "edit post" do
    setup :sign_in_admin

    setup do
      {:ok, post} = Posts.create_post(%{"title" => "Original Title", "body" => "Body."})
      %{post: post}
    end

    test "loads the post into the form", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, ~p"/posts/#{post.id}/edit")

      assert has_element?(view, "#post_title[value='Original Title']")
      assert has_element?(view, "#view-post[href='/posts/original-title']")
    end

    test "loads and saves tags", %{conn: conn, post: post} do
      {:ok, _post} = Posts.update_post(post, %{"tag_list" => "otp"})
      {:ok, view, _html} = live(conn, ~p"/posts/#{post.id}/edit")

      assert has_element?(view, "#post_tag_list[value='otp']")

      view |> form("#post-form", post: %{tag_list: "OTP, Live View"}) |> render_submit()

      assert post.id |> Posts.get_post!() |> Map.fetch!(:tags) |> Enum.map(& &1.name) ==
               ["live-view", "otp"]
    end

    test "shows a tag error and doesn't save", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, ~p"/posts/#{post.id}/edit")

      view |> form("#post-form", post: %{tag_list: "a,b,c,d,e,f,g,h,i"}) |> render_change()
      assert has_element?(view, "#post-form p", "use at most 8 tags")
    end

    test "shows the page budget, under budget for a short post", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, ~p"/posts/#{post.id}/edit")

      assert has_element?(view, "#budget-first[data-over='false']")
      assert has_element?(view, "#budget-total")
    end

    test "warns when the html goes over the first round trip", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, ~p"/posts/#{post.id}/edit")
      # Random text barely compresses, so 30 KB of it stays over 14 KB gzipped.
      body = 30_000 |> :crypto.strong_rand_bytes() |> Base.encode64()

      view |> form("#post-form", post: %{body: body}) |> render_change()

      assert has_element?(view, "#budget-first[data-over='true']")
    end

    test "picking art previews it and saves it", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, ~p"/posts/#{post.id}/edit")
      refute has_element?(view, "#preview-art")

      view |> form("#post-form", post: %{art: "donut"}) |> render_change()
      assert has_element?(view, "#preview-art-donut[data-ascii-piece='donut']")

      view |> form("#post-form", post: %{art: "donut"}) |> render_submit()
      assert Posts.get_post!(post.id).art == "donut"
    end

    test "saves changes to the database", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, ~p"/posts/#{post.id}/edit")

      view
      |> form("#post-form", post: %{title: "Updated Title"})
      |> render_submit()

      assert Posts.get_post!(post.id).title == "Updated Title"
    end

    test "raises for an unknown id", %{conn: conn} do
      assert_raise Ecto.NoResultsError, fn -> live(conn, ~p"/posts/999999/edit") end
    end
  end

  describe "publishing" do
    setup :sign_in_admin

    setup do
      {:ok, post} = Posts.create_post(%{"title" => "To Publish", "body" => "Body."})
      %{post: post}
    end

    test "publish now publishes, keeping unsaved edits", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, ~p"/posts/#{post.id}/edit")
      assert has_element?(view, "#post-status", "draft")

      view |> form("#post-form", post: %{body: "Edited before publishing."}) |> render_change()
      view |> element("#publish-now") |> render_click()

      post = Posts.get_post!(post.id)
      assert Posts.status(post) == :published
      assert post.body == "Edited before publishing."
      assert has_element?(view, "#post-status", "published")
      refute has_element?(view, "#publish-now")
    end

    test "unpublish makes it a draft again", %{conn: conn, post: post} do
      {:ok, post} = Posts.update_post(post, %{"published_at" => ~U[2025-01-01 00:00:00Z]})
      {:ok, view, _html} = live(conn, ~p"/posts/#{post.id}/edit")

      view |> element("#unpublish", "unpublish") |> render_click()

      assert Posts.get_post!(post.id).published_at == nil
      assert has_element?(view, "#post-status", "draft")
    end

    test "a future publish time schedules the post", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, ~p"/posts/#{post.id}/edit")

      view
      |> form("#post-form", post: %{published_at: "2099-01-01T09:30"})
      |> render_submit()

      assert Posts.get_post!(post.id).published_at == ~U[2099-01-01 09:30:00Z]
      assert has_element?(view, "#post-status", "scheduled for 2099-01-01 09:30 UTC")
      assert has_element?(view, "#unpublish", "cancel schedule")
      assert has_element?(view, "#publish-now")
    end
  end

  describe "deleting" do
    setup :sign_in_admin

    test "removes the post and its discussion, then goes home", %{conn: conn} do
      {:ok, post} = Posts.create_post(%{"title" => "Doomed", "body" => "Body."})

      {:ok, _} =
        Blog.Discussions.create_comment(post, %{"author" => "ada", "body" => "Hi."})

      {:ok, view, _html} = live(conn, ~p"/posts/#{post.id}/edit")
      assert has_element?(view, "#delete-post[data-confirm]")

      assert {:error, {:live_redirect, %{to: "/"}}} =
               view |> element("#delete-post") |> render_click()

      assert_raise Ecto.NoResultsError, fn -> Posts.get_post!(post.id) end
    end

    test "isn't offered for a new post", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/posts/new")
      refute has_element?(view, "#delete-post")
    end
  end

  describe "slugs" do
    setup :sign_in_admin

    test "are editable on a draft", %{conn: conn} do
      {:ok, post} = Posts.create_post(%{"title" => "Draft", "body" => "B"})
      {:ok, view, _html} = live(conn, ~p"/posts/#{post.id}/edit")

      assert has_element?(view, "#post_slug")
      refute has_element?(view, "#slug-locked")
    end

    test "are locked on a published post", %{conn: conn} do
      {:ok, post} =
        Posts.create_post(%{
          "title" => "Live",
          "body" => "B",
          "published_at" => ~U[2025-01-01 00:00:00Z]
        })

      {:ok, view, _html} = live(conn, ~p"/posts/#{post.id}/edit")

      refute has_element?(view, "#post_slug")
      assert has_element?(view, "#slug-locked", "live")
    end

    test "unlock when the post is unpublished", %{conn: conn} do
      {:ok, post} =
        Posts.create_post(%{
          "title" => "Live",
          "body" => "B",
          "published_at" => ~U[2025-01-01 00:00:00Z]
        })

      {:ok, view, _html} = live(conn, ~p"/posts/#{post.id}/edit")
      view |> element("#unpublish") |> render_click()

      assert has_element?(view, "#post_slug")
    end
  end

  describe "autosave" do
    setup :sign_in_admin

    setup do
      {:ok, post} = Posts.create_post(%{"title" => "Draft", "body" => "First words."})
      %{post: post}
    end

    # The editor schedules {:autosave, seq} after each change; tests send it
    # themselves instead of waiting out the delay.
    defp fire_autosave(view, seq) do
      send(view.pid, {:autosave, seq})
      render(view)
    end

    test "saves a draft after a pause, and says so", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, ~p"/posts/#{post.id}/edit")

      view |> form("#post-form", post: %{body: "More words."}) |> render_change()
      assert has_element?(view, "#autosave-status", "unsaved changes")
      assert Posts.get_post!(post.id).body == "First words."

      fire_autosave(view, 1)

      assert Posts.get_post!(post.id).body == "More words."
      assert has_element?(view, "#autosave-status", "saved")
    end

    test "only the timer from the latest change saves", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, ~p"/posts/#{post.id}/edit")

      view |> form("#post-form", post: %{body: "One."}) |> render_change()
      view |> form("#post-form", post: %{body: "One. Two."}) |> render_change()

      fire_autosave(view, 1)
      assert Posts.get_post!(post.id).body == "First words."

      fire_autosave(view, 2)
      assert Posts.get_post!(post.id).body == "One. Two."
    end

    test "never saves the publish time", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, ~p"/posts/#{post.id}/edit")

      view
      |> form("#post-form", post: %{body: "Edited.", published_at: "2025-01-01T09:00"})
      |> render_change()

      fire_autosave(view, 1)

      post = Posts.get_post!(post.id)
      assert post.body == "Edited."
      assert post.published_at == nil
      # The pending publish time is still in the form, unsaved.
      assert has_element?(view, "#autosave-status", "unsaved changes")
      assert has_element?(view, "#post_published_at[value='2025-01-01T09:00']")
    end

    test "doesn't save an invalid post", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, ~p"/posts/#{post.id}/edit")

      view |> form("#post-form", post: %{title: ""}) |> render_change()
      fire_autosave(view, 1)

      assert Posts.get_post!(post.id).title == "Draft"
      assert has_element?(view, "#autosave-status", "fix the errors")
    end

    test "leaves a published post to an explicit save", %{conn: conn, post: post} do
      {:ok, post} = Posts.update_post(post, %{"published_at" => ~U[2025-01-01 00:00:00Z]})
      {:ok, view, _html} = live(conn, ~p"/posts/#{post.id}/edit")

      view |> form("#post-form", post: %{body: "Half-written"}) |> render_change()
      fire_autosave(view, 1)

      assert Posts.get_post!(post.id).body == "First words."
      assert has_element?(view, "#autosave-status", "save to update the live post")
    end
  end

  describe "live preview" do
    setup :sign_in_admin

    test "starts empty on a new post", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/posts/new")

      assert has_element?(view, "#post-preview #preview-empty")
      refute has_element?(view, "#preview-title")
    end

    test "renders the saved post on open", %{conn: conn} do
      {:ok, post} = Posts.create_post(%{"title" => "Saved", "body" => "Some *saved* text."})
      {:ok, view, _html} = live(conn, ~p"/posts/#{post.id}/edit")

      assert has_element?(view, "#preview-title", "Saved")
      assert has_element?(view, "#post-preview em", "saved")
    end

    test "follows the form as Markdown is typed", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/posts/new")

      view
      |> form("#post-form",
        post: %{title: "Draft", body: "## Heading\n\n```elixir\nIO.puts(1)\n```"}
      )
      |> render_change()

      assert has_element?(view, "#preview-title", "Draft")
      assert has_element?(view, "#post-preview h2", "Heading")
      # Highlighted the same way as the published page.
      assert has_element?(view, "#post-preview pre [class^='l-']")
      refute has_element?(view, "#preview-empty")
    end

    test "escapes raw HTML like the published page does", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/posts/new")

      view
      |> form("#post-form", post: %{title: "T", body: "<script id=\"evil\">x</script>"})
      |> render_change()

      refute has_element?(view, "#post-preview script")
    end

    test "the body field types tabs", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/posts/new")

      assert has_element?(view, "#post_body[phx-hook]")
      assert has_element?(view, "#tab-hint")
    end
  end
end
