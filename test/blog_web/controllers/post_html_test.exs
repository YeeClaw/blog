defmodule BlogWeb.PostHTMLTest do
  use ExUnit.Case, async: true

  alias BlogWeb.PostHTML

  describe "excerpt/1" do
    test "skips headings and code to find the first paragraph" do
      body = "## Intro\n\n```elixir\nx = 1\n```\n\nThe real *first* paragraph.\n\nSecond."
      assert PostHTML.excerpt(body) == "The real first paragraph."
    end

    test "keeps link text and drops the URL" do
      assert PostHTML.excerpt("See [the docs](https://hexdocs.pm) first.") ==
               "See the docs first."
    end

    test "keeps underscores in names like published_at" do
      assert PostHTML.excerpt("This post has no `published_at`.") ==
               "This post has no published_at."
    end

    test "cuts long text at a word boundary" do
      excerpt = PostHTML.excerpt(String.duplicate("word ", 60))

      assert String.ends_with?(excerpt, "word…")
      assert String.length(excerpt) <= 156
    end

    test "is empty when there is no prose" do
      assert PostHTML.excerpt("## Only a heading") == ""
    end
  end

  describe "reading_minutes/1" do
    test "never reports less than a minute" do
      assert PostHTML.reading_minutes("short") == 1
    end

    test "rounds up at 200 words a minute" do
      assert PostHTML.reading_minutes(String.duplicate("w ", 201)) == 2
    end
  end
end
