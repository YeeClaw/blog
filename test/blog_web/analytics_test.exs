defmodule BlogWeb.AnalyticsTest do
  use BlogWeb.ConnCase, async: false

  import BlogWeb.AnalyticsHelpers
  import Phoenix.LiveViewTest

  alias Blog.Posts

  setup :enable_analytics

  setup %{conn: conn} do
    {:ok, post} =
      Posts.create_post(%{
        "title" => "Counted",
        "body" => "Body.",
        "published_at" => DateTime.utc_now()
      })

    %{post: post, conn: put_req_header(conn, "user-agent", browser_user_agent())}
  end

  describe "full page loads" do
    test "count a static page, with its query string and referrer", %{conn: conn, post: post} do
      conn
      |> put_req_header("referer", "https://news.example/")
      |> get(~p"/posts/#{post.slug}?utm_source=feed")

      assert_receive {:plausible, headers, body}
      assert body["url"] =~ ~r{/posts/counted\?utm_source=feed$}
      assert body["referrer"] == "https://news.example/"
      assert headers["user-agent"] == browser_user_agent()
      assert headers["x-forwarded-for"] == "127.0.0.1"
    end

    test "count a LiveView page once, not again when it connects", %{conn: conn} do
      {:ok, _view, _html} = live(conn, ~p"/")

      assert_receive {:plausible, _headers, %{"url" => url}}
      assert URI.parse(url).path == "/"
      refute_receive {:plausible, _, _}, 100
    end

    test "skip what isn't a page view", %{conn: conn, post: post} do
      get(conn, ~p"/feed.xml")
      get(conn, ~p"/sitemap.xml")
      get(conn, ~p"/auth/sign-out")
      assert_error_sent 404, fn -> get(conn, ~p"/posts/missing") end

      refute_receive {:plausible, _, _}, 100

      get(put_req_header(conn, "sec-purpose", "prefetch;prerender"), ~p"/posts/#{post.slug}")
      get(put_req_header(conn, "user-agent", "Googlebot/2.1"), ~p"/posts/#{post.slug}")
      refute_receive {:plausible, _, _}, 100
    end

    test "skip admins", %{conn: conn, post: post} do
      conn |> sign_in(user_fixture(admin: true)) |> get(~p"/posts/#{post.slug}")
      refute_receive {:plausible, _, _}, 100
    end

    test "count signed-in readers who aren't admins", %{conn: conn, post: post} do
      conn |> sign_in(user_fixture()) |> get(~p"/posts/#{post.slug}")
      assert_receive {:plausible, _, _}
    end
  end

  describe "live navigation" do
    # LiveViewTest can't follow a navigate link over the same socket, so these
    # join the way LiveView's client does after live navigation: with the page
    # navigated from in _live_referer (the test client always sends _mounts 0).
    defp navigate(conn, to) do
      conn
      |> put_connect_params(%{"_live_referer" => "http://localhost:4000/"})
      |> live(to)
    end

    test "counts a LiveView reached without a page load", %{conn: conn, post: post} do
      {:ok, _view, _html} = navigate(conn, ~p"/posts/#{post.slug}/discuss")

      # One from the plug (live/2 makes an HTTP request first), and one from
      # the navigation itself, with the reader's own agent.
      assert_receive {:plausible, _, %{"url" => first}}
      assert_receive {:plausible, headers, %{"url" => second}}
      assert URI.parse(first).path == "/posts/counted/discuss"
      assert URI.parse(second).path == "/posts/counted/discuss"
      assert headers["user-agent"] == browser_user_agent()
      refute_receive {:plausible, _, _}, 100
    end

    test "skips admins", %{conn: conn, post: post} do
      {:ok, _view, _html} =
        conn |> sign_in(user_fixture(admin: true)) |> navigate(~p"/posts/#{post.slug}/discuss")

      refute_receive {:plausible, _, _}, 100
    end
  end
end
