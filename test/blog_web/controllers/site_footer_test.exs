defmodule BlogWeb.SiteFooterTest do
  use BlogWeb.ConnCase

  import Phoenix.LiveViewTest

  alias BlogWeb.Layouts

  test "the version comes from mix.exs" do
    assert Layouts.version() == Mix.Project.config()[:version]
  end

  test "static pages show the feed link and the version", %{conn: conn} do
    doc = conn |> get(~p"/about") |> html_response(200) |> LazyHTML.from_document()

    assert doc |> LazyHTML.query("#footer-rss") |> LazyHTML.attribute("href") == ["/rss.xml"]
    assert doc |> LazyHTML.query("#site-version") |> LazyHTML.text() =~ "v#{Layouts.version()}"

    assert doc |> LazyHTML.query("#site-version") |> LazyHTML.attribute("href") == [
             "https://forge.coltco.net/austin/blog/releases/tag/v#{Layouts.version()}"
           ]
  end

  test "the footer carries the copyright notice", %{conn: conn} do
    doc = conn |> get(~p"/about") |> html_response(200) |> LazyHTML.from_document()
    notice = doc |> LazyHTML.query("#site-copyright") |> LazyHTML.text()

    assert notice =~ "© #{Date.utc_today().year} Austin Colt."
    assert notice =~ "All rights reserved."
  end

  test "LiveView pages show the footer too", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    assert has_element?(view, "#footer-rss[href='/rss.xml']")
    assert has_element?(view, "#site-version", "v#{Layouts.version()}")
    assert has_element?(view, "#site-copyright", "Austin Colt")
  end
end
