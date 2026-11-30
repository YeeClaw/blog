defmodule BlogWeb.AnalyticsHelpers do
  @moduledoc """
  Turns analytics on for a test and captures what would be sent to
  Plausible. Analytics config is global, so tests using this aren't async.
  """
  import ExUnit.Callbacks, only: [on_exit: 1]

  @firefox "Mozilla/5.0 (X11; Linux x86_64; rv:128.0) Gecko/20100101 Firefox/128.0"

  def browser_user_agent, do: @firefox

  @doc """
  Setup: points analytics at a stub Plausible that sends each event to the
  test process as `{:plausible, headers, body}`.
  """
  def enable_analytics(_context) do
    original = Application.get_env(:blog, Blog.Analytics, [])

    Application.put_env(
      :blog,
      Blog.Analytics,
      Keyword.merge(original, url: "https://plausible.test", domain: "blog.test")
    )

    on_exit(fn -> Application.put_env(:blog, Blog.Analytics, original) end)

    test = self()

    Req.Test.stub(Blog.Analytics, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      send(test, {:plausible, Map.new(conn.req_headers), Jason.decode!(body)})
      conn |> Plug.Conn.put_status(202) |> Req.Test.json(%{})
    end)

    :ok
  end
end
