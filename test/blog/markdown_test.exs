defmodule Blog.MarkdownTest do
  use ExUnit.Case, async: true

  alias Blog.Markdown

  defp code_block(lang, code), do: Markdown.to_html("```#{lang}\n#{code}\n```")

  describe "code blocks" do
    test "highlights a known language with token classes, not inline colours" do
      doc =
        "elixir"
        |> code_block(~s|def hi(name), do: "hi " <> name # greet|)
        |> LazyHTML.from_fragment()

      assert doc |> LazyHTML.query("code.language-elixir .l-keyword-function") |> LazyHTML.text() ==
               "def"

      assert doc |> LazyHTML.query("code .l-comment") |> LazyHTML.text() == "# greet"
      assert LazyHTML.query(doc, "code [class^='l-string']") |> Enum.count() > 0
      assert LazyHTML.query(doc, "[style]") |> Enum.empty?()
    end

    test "understands common fence names" do
      assert code_block("ex", "x = 1") =~ "language-elixir"
      assert code_block("sh", "ls -la") =~ "language-bash"
    end

    test "renders an unknown language as plain, escaped text" do
      html = code_block("cobol", "DISPLAY '<b>'.")

      assert html =~ "language-plaintext"
      assert html =~ "&lt;b&gt;"
      refute html =~ "<b>"
    end

    test "escapes markup inside highlighted code" do
      html = code_block("html", ~s|<script>alert("x")</script>|)

      refute html =~ "<script>"
      assert html =~ "&lt;"
    end
  end
end
