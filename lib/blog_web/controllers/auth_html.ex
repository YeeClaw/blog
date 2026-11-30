defmodule BlogWeb.AuthHTML do
  @moduledoc "Pages for signing in and out."
  use BlogWeb, :html

  embed_templates "auth_html/*"
end
