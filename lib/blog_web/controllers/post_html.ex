defmodule BlogWeb.PostHTML do
  @moduledoc """
  Templates rendered by `BlogWeb.PostController`, and the small text helpers
  they need.
  """
  use BlogWeb, :html

  embed_templates "post_html/*"

  @words_per_minute 200
  @excerpt_length 155

  @doc """
  Whole minutes to read `body`, never less than one.
  """
  @spec reading_minutes(String.t()) :: pos_integer()
  def reading_minutes(body) do
    words = body |> String.split(~r/\s+/, trim: true) |> length()
    max(1, ceil(words / @words_per_minute))
  end

  @doc """
  A plain-text summary for the meta description: the first prose paragraph of
  the Markdown, with inline markup removed, cut at a word boundary.
  """
  @spec excerpt(String.t()) :: String.t()
  def excerpt(body) do
    body
    |> String.split(~r/\n\s*\n/, trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.find("", &prose?/1)
    |> String.replace(~r/!?\[([^\]]*)\]\([^)]*\)/, "\\1")
    |> String.replace(~r/[`*]|~~/, "")
    |> String.replace(~r/\s+/, " ")
    |> truncate()
  end

  # Headings, code fences, lists, quotes, tables and raw HTML are not prose.
  defp prose?(block), do: not String.match?(block, ~r/^(#|```|~~~|[-*+] |\d+\. |>|\||<)/)

  defp truncate(text) do
    if String.length(text) <= @excerpt_length, do: text, else: cut(text)
  end

  defp cut(text) do
    cut =
      text
      |> String.slice(0, @excerpt_length)
      |> String.replace(~r/\s+\S*$/, "")

    cut <> "…"
  end

  @doc """
  A post's date as shown on the page, e.g. `2025-12-14`, or `draft`.
  """
  @spec display_date(DateTime.t() | nil) :: String.t()
  def display_date(nil), do: "draft"
  def display_date(%DateTime{} = at), do: at |> DateTime.to_date() |> Date.to_iso8601()
end
