defmodule Blog.ArtTest do
  use Blog.DataCase, async: true

  alias Blog.Art
  alias Blog.Posts

  test "lists every vendored text piece with its size" do
    assert length(Art.pieces()) == 129
    assert %{category: "shapes", cols: 40, rows: 22} = Art.get("donut")
    assert Art.get("rust") == nil
  end

  test "groups the pieces by category for the editor" do
    groups = Art.grouped_options()

    assert {"shapes", shapes} = List.keyfind(groups, "shapes", 0)
    assert {"donut", "donut"} in shapes
    assert groups |> Enum.flat_map(&elem(&1, 1)) |> length() == 129
  end

  test "a post takes a known piece, an empty choice, and nothing else" do
    assert {:ok, %{art: "donut"}} =
             Posts.create_post(%{"title" => "A", "body" => "B", "art" => "donut"})

    assert {:ok, %{art: nil}} = Posts.create_post(%{"title" => "C", "body" => "B", "art" => ""})

    assert {:error, changeset} =
             Posts.create_post(%{"title" => "D", "body" => "B", "art" => "rust"})

    assert %{art: [_]} = errors_on(changeset)
  end
end
