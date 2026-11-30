defmodule BlogWeb.ErrorHTMLTest do
  use BlogWeb.ConnCase, async: true

  import Phoenix.Template, only: [render_to_string: 4]

  defp doc(body), do: LazyHTML.from_document(body)

  test "a missing post gets the 404 page, with the path it looked for", %{conn: conn} do
    {404, _headers, body} = assert_error_sent 404, fn -> get(conn, ~p"/posts/no-such-post") end
    doc = doc(body)

    assert doc |> LazyHTML.query("h1") |> LazyHTML.text() =~ "no such page"
    assert doc |> LazyHTML.query("#error-path") |> LazyHTML.text() =~ "/posts/no-such-post"
    assert doc |> LazyHTML.query("meta[name='robots'][content='noindex']") |> Enum.count() == 1
    assert doc |> LazyHTML.query("script") |> Enum.empty?()
    assert doc |> LazyHTML.query("a[href='/']") |> Enum.count() >= 1
  end

  test "escapes the path it shows", %{conn: conn} do
    {404, _headers, body} =
      assert_error_sent 404, fn -> get(conn, "/posts/%3Cscript%3Ex%3C%2Fscript%3E") end

    refute body =~ "<script>x"
    assert doc(body) |> LazyHTML.query("script") |> Enum.empty?()
  end

  test "renders 404 without a request" do
    html = render_to_string(BlogWeb.ErrorHTML, "404", "html", [])
    assert html =~ "no such page"
    assert html =~ "cd that page"
  end

  test "renders the 500 page without the database or session" do
    html = render_to_string(BlogWeb.ErrorHTML, "500", "html", [])

    assert html =~ "something broke on our end"
    assert html =~ "<style>"
    refute html =~ "<script"
  end

  test "other statuses get their status message" do
    assert render_to_string(BlogWeb.ErrorHTML, "403", "html", []) == "Forbidden"
  end
end
