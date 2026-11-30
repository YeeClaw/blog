defmodule BlogWeb.HeaderAccountTest do
  use BlogWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Blog.Posts

  setup do
    {:ok, post} =
      Posts.create_post(%{
        "title" => "Header Post",
        "body" => "Body.",
        "published_at" => DateTime.utc_now()
      })

    %{post: post}
  end

  defp doc(conn, path), do: conn |> get(path) |> html_response(200) |> LazyHTML.from_document()

  defp href(doc, selector), do: doc |> LazyHTML.query(selector) |> LazyHTML.attribute("href")

  describe "on a static page" do
    test "readers get a signin/ link back to the page", %{conn: conn, post: post} do
      doc = doc(conn, ~p"/posts/#{post.slug}")

      assert [link] = href(doc, "header #nav-sign-in")
      assert URI.decode_query(URI.parse(link).query)["state"] == "/posts/#{post.slug}"
      assert doc |> LazyHTML.query("#nav-member") |> Enum.empty?()
    end

    test "members see their name and signout/", %{conn: conn, post: post} do
      user = user_fixture(username: "austin")
      doc = conn |> sign_in(user) |> doc(~p"/posts/#{post.slug}")

      assert doc |> LazyHTML.query("header #nav-member") |> LazyHTML.text() =~ "austin"
      assert href(doc, "header #nav-sign-out") == ["/auth/sign-out"]
      assert doc |> LazyHTML.query("#nav-sign-in") |> Enum.empty?()
    end

    test "still loads no script and sets no cookie for readers", %{conn: conn} do
      conn = get(conn, ~p"/about")
      doc = conn |> html_response(200) |> LazyHTML.from_document()

      assert doc |> LazyHTML.query("script:not([type='application/ld+json'])") |> Enum.empty?()
      assert get_resp_header(conn, "set-cookie") == []
    end
  end

  describe "on a LiveView page" do
    test "readers get a signin/ link back to the page", %{conn: conn, post: post} do
      {:ok, view, _html} = live(conn, ~p"/posts/#{post.slug}/discuss")

      assert has_element?(
               view,
               "#nav-sign-in[href*='state=%2Fposts%2F#{post.slug}%2Fdiscuss']"
             )
    end

    test "members see their name and signout/", %{conn: conn} do
      {:ok, view, _html} = live(sign_in(conn, user_fixture(username: "austin")), ~p"/")

      assert has_element?(view, "#nav-member", "austin")
      assert has_element?(view, "#nav-sign-out[href='/auth/sign-out']")
      refute has_element?(view, "#nav-sign-in")
    end
  end

  describe "the sign-out page" do
    test "asks before signing out, then signs out", %{conn: conn} do
      conn = sign_in(conn, user_fixture(username: "austin"))
      page = doc(conn, ~p"/auth/sign-out")

      assert page |> LazyHTML.query("#sign-out-form") |> Enum.count() == 1
      assert page |> LazyHTML.query("input[name='_method'][value='delete']") |> Enum.count() == 1

      conn = conn |> recycle() |> delete(~p"/auth/sign-out")
      assert redirected_to(conn) == "/"
    end

    test "tells readers they aren't signed in", %{conn: conn} do
      page = doc(conn, ~p"/auth/sign-out")

      assert page |> LazyHTML.query("#sign-out-form") |> Enum.empty?()
      assert page |> LazyHTML.text() =~ "not signed in"
    end
  end
end
