defmodule BlogWeb.PageHTML do
  @moduledoc """
  This module contains pages rendered by PageController.

  See the `page_html` directory for all templates available.
  """
  use BlogWeb, :html

  embed_templates "page_html/*"

  @doc """
  What an admin is told about the about page's state: readers see the
  placeholder until the .about post is written and published.
  """
  def admin_note(_status, nil), do: "not written yet: readers see the placeholder"
  def admin_note(:draft, _html), do: "draft: readers see the placeholder until you publish"

  def admin_note(:scheduled, _html),
    do: "scheduled: readers see the placeholder until it goes out"

  def admin_note(:published, _html), do: "published"
end
