defmodule BlogWeb.AboutPageTest do
  use BlogWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Blog.Posts
  alias Blog.Posts.Post

  defp about, do: Blog.Repo.get_by!(Post, slug: ".about")
  defp doc(conn), do: conn |> get(~p"/about") |> html_response(200) |> LazyHTML.from_document()
  defp has?(doc, selector), do: not Enum.empty?(LazyHTML.query(doc, selector))

  defp publish_about(body) do
    {:ok, about} =
      Posts.update_post(about(), %{"body" => body, "published_at" => ~U[2025-01-01 00:00:00Z]})

    about
  end

  test "readers see the placeholder until .about is published", %{conn: conn} do
    {:ok, _} = Posts.update_post(about(), %{"body" => "A draft."})
    doc = doc(conn)

    assert has?(doc, "#about-placeholder")
    refute has?(doc, "#about-body")
    refute has?(doc, "#about-admin")
  end

  test "readers see the published .about, rendered as Markdown", %{conn: conn} do
    publish_about("I write about **Elixir**.\n\n## Elsewhere\n\nOn the forge.")
    doc = doc(conn)

    assert doc |> LazyHTML.query("#about-body strong") |> LazyHTML.text() == "Elixir"
    assert doc |> LazyHTML.query("#about-body h2") |> LazyHTML.text() =~ "Elsewhere"
    refute has?(doc, "#about-placeholder")

    assert doc |> LazyHTML.query("meta[name='description']") |> LazyHTML.attribute("content") ==
             ["I write about Elixir."]
  end

  test "stays a static page", %{conn: conn} do
    publish_about("Hello.")
    conn = get(conn, ~p"/about")
    doc = conn |> html_response(200) |> LazyHTML.from_document()

    refute has?(doc, "script:not([type='application/ld+json'])")
    assert get_resp_header(conn, "set-cookie") == []
  end

  test "admins see the draft's state and an edit link", %{conn: conn} do
    doc = conn |> sign_in(user_fixture(admin: true)) |> doc()

    assert doc |> LazyHTML.query("#about-admin") |> LazyHTML.text() =~ "not written yet"

    assert doc |> LazyHTML.query("#edit-about") |> LazyHTML.attribute("href") ==
             ["/posts/#{about().id}/edit"]
  end

  test "admins see a published page as published", %{conn: conn} do
    publish_about("Hello.")
    doc = conn |> sign_in(user_fixture(admin: true)) |> doc()

    assert doc |> LazyHTML.query("#about-admin") |> LazyHTML.text() =~ "published"
    assert has?(doc, "#about-body")
  end

  test "isn't reachable as a post or a discussion", %{conn: conn} do
    publish_about("Hello.")

    assert_error_sent 404, fn -> get(conn, "/posts/.about") end
    assert_error_sent 404, fn -> get(conn, "/posts/.about/discuss") end
  end

  test "stays out of the feed and the sitemap", %{conn: conn} do
    publish_about("Hello from the about page.")

    refute conn |> get(~p"/feed.xml") |> response(200) =~ "Hello from the about page"
    refute build_conn() |> get(~p"/sitemap.xml") |> response(200) =~ ".about"
  end

  describe "the editor" do
    setup :sign_in_admin

    test "edits .about as the about page", %{conn: conn} do
      about = about()
      {:ok, view, _html} = live(conn, ~p"/posts/#{about.id}/edit")

      assert render(view) =~ "edit about page"
      refute has_element?(view, "#post_title")
      refute has_element?(view, "#post_slug")
      refute has_element?(view, "#delete-post")
      assert has_element?(view, "#view-post[href='/about']", "view page")

      view |> form("#post-form", post: %{body: "Written in the editor."}) |> render_submit()
      view |> element("#publish-now") |> render_click()

      assert Posts.get_about().body == "Written in the editor."
    end

    test "won't delete .about, even when asked directly", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/posts/#{about().id}/edit")

      render_click(view, "delete", %{})

      assert Blog.Repo.get_by(Post, slug: ".about")
      assert has_element?(view, "#flash-error", "can't be deleted")
    end
  end
end
