defmodule BlogWeb.PageBudgetTest do
  use BlogWeb.ConnCase, async: true

  alias Blog.Posts
  alias BlogWeb.PageBudget

  setup do
    {:ok, post} =
      Posts.create_post(%{
        "title" => "Measured",
        "body" => "Some *text*.",
        "tag_list" => "otp",
        "published_at" => ~U[2025-12-14 18:30:00Z]
      })

    %{post: Posts.get_post!(post.id)}
  end

  test "renders exactly the page a reader gets", %{conn: conn, post: post} do
    served = conn |> get(~p"/posts/#{post.slug}") |> html_response(200)

    assert IO.iodata_to_binary(PageBudget.render_page(post)) == served
  end

  test "measures the gzipped html, and adds nothing without art", %{post: post} do
    budget = PageBudget.measure(post)

    assert budget.html > 0 and budget.html < budget.first_round_trip
    assert budget.art == 0
    assert budget.total == budget.html
  end

  test "measures an unsaved post with no title, body or timestamps" do
    assert %{html: html} = PageBudget.measure(%Blog.Posts.Post{tags: []})
    assert html > 0
  end
end
