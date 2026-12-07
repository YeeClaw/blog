defmodule Blog.Posts.TagTest do
  use ExUnit.Case, async: true

  alias Blog.Posts.Tag

  doctest Tag

  describe "normalize/1" do
    test "lowercases, trims and hyphenates" do
      assert Tag.normalize("  Live View ") == "live-view"
      assert Tag.normalize("snake_case") == "snake-case"
      assert Tag.normalize("ELIXIR") == "elixir"
    end

    test "drops punctuation and repeated or edge hyphens" do
      assert Tag.normalize("C++ / Rust!") == "c-rust"
      assert Tag.normalize("--otp--") == "otp"
      assert Tag.normalize("é") == ""
    end
  end

  describe "parse_list/1" do
    test "keeps first-written order and drops duplicates and blanks" do
      assert Tag.parse_list("Phoenix, elixir, , PHOENIX,") == ["phoenix", "elixir"]
    end

    test "treats nil and empty as no tags" do
      assert Tag.parse_list(nil) == []
      assert Tag.parse_list("  ") == []
    end
  end
end
