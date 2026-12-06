defmodule BlogWeb.PostLive.IndexTagsTest do
  use BlogWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Blog.Posts

  setup do
    now = DateTime.utc_now() |> DateTime.add(-60) |> DateTime.truncate(:second)

    {:ok, otp} =
      Posts.create_post(%{
        "title" => "Supervisors",
        "body" => "B",
        "tag_list" => "otp, elixir",
        "published_at" => now
      })

    {:ok, web} =
      Posts.create_post(%{
        "title" => "Routers",
        "body" => "B",
        "tag_list" => "phoenix",
        "published_at" => now
      })

    {:ok, _draft} =
      Posts.create_post(%{"title" => "Draft", "body" => "B", "tag_list" => "secret"})

    %{otp: otp, web: web}
  end

  test "lists the tags on visible posts", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    assert has_element?(view, "#tag-filter-otp")
    assert has_element?(view, "#tag-filter-phoenix")
    refute has_element?(view, "#tag-filter-secret")
  end

  test "?tag= shows only that tag's posts", %{conn: conn, otp: otp, web: web} do
    {:ok, view, _html} = live(conn, ~p"/?tag=otp")

    assert has_element?(view, "#posts a[href='/posts/#{otp.slug}']")
    refute has_element?(view, "#posts a[href='/posts/#{web.slug}']")
    assert has_element?(view, "#tag-filter-otp[aria-current]")
    assert has_element?(view, "#clear-tag")
  end

  test "a tag link filters, and clicking it again clears", %{conn: conn, web: web} do
    {:ok, view, _html} = live(conn, ~p"/")

    view |> element("#tag-filter-otp") |> render_click()
    assert_patch(view, ~p"/?tag=otp")
    refute has_element?(view, "#posts a[href='/posts/#{web.slug}']")

    view |> element("#tag-filter-otp") |> render_click()
    assert_patch(view, ~p"/")
    assert has_element?(view, "#posts a[href='/posts/#{web.slug}']")
  end

  test "search stays inside the tag", %{conn: conn, otp: otp} do
    {:ok, view, _html} = live(conn, ~p"/?tag=otp")

    view |> element("#post-search") |> render_change(%{"q" => "Routers"})
    assert has_element?(view, "#posts-empty")

    view |> element("#post-search") |> render_change(%{"q" => "Super"})
    assert has_element?(view, "#posts a[href='/posts/#{otp.slug}']")
  end

  test "an unknown or unnormalized tag still works", %{conn: conn, otp: otp} do
    {:ok, view, _html} = live(conn, ~p"/?tag=OTP")
    assert has_element?(view, "#posts a[href='/posts/#{otp.slug}']")

    {:ok, view, _html} = live(conn, ~p"/?tag=nope")
    assert has_element?(view, "#posts-empty")
  end
end
