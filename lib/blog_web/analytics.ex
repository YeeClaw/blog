defmodule BlogWeb.Analytics do
  @moduledoc """
  Counts page views for `Blog.Analytics`.

  As a plug (on the `:static` and `:browser` pipelines) it counts each full
  page load once the response is ready: GET, status 200, HTML only, never
  an admin, never a browser prefetch.

  As an `on_mount` hook it counts the navigations a LiveView makes without
  an HTTP request: live navigation between LiveViews and patches within one
  (in practice, moving between discussion threads). A LiveView's first mount
  after a page load isn't counted again, since the plug already counted that
  load.
  """
  import Plug.Conn

  alias Blog.Analytics
  alias BlogWeb.ClientIP
  alias BlogWeb.UserAuth

  # Routes that aren't reading: signing in and out, development tools.
  @untracked_prefixes ["/auth/", "/dev/"]

  @doc false
  def init(opts), do: opts

  @doc false
  def call(conn, _opts) do
    if Analytics.enabled?() and conn.method == "GET" and not prefetch?(conn) and
         not String.starts_with?(conn.request_path, @untracked_prefixes) do
      register_before_send(conn, &maybe_track/1)
    else
      conn
    end
  end

  # Browsers mark speculative loads; they aren't views until clicked.
  defp prefetch?(conn) do
    Enum.any?(get_req_header(conn, "sec-purpose") ++ get_req_header(conn, "purpose"), fn value ->
      String.contains?(value, "prefetch")
    end)
  end

  defp maybe_track(conn) do
    if conn.status == 200 and html?(conn) and not UserAuth.admin?(conn.assigns[:current_user]) do
      Analytics.track_pageview(%{
        url: Phoenix.Controller.current_url(conn),
        referrer: List.first(get_req_header(conn, "referer")),
        user_agent: List.first(get_req_header(conn, "user-agent")),
        ip: ClientIP.from_conn(conn)
      })
    end

    conn
  end

  defp html?(conn) do
    case get_resp_header(conn, "content-type") do
      ["text/html" <> _ | _] -> true
      _ -> false
    end
  end

  @doc false
  def on_mount(:track_navigation, _params, _session, socket) do
    socket =
      if Analytics.enabled?() and Phoenix.LiveView.connected?(socket) and
           not UserAuth.admin?(socket.assigns[:current_user]) do
        # Connect info only exists during mount, so the reader's details are
        # kept for the handle_params hook.
        reader = %{
          user_agent: Phoenix.LiveView.get_connect_info(socket, :user_agent),
          ip: ClientIP.from_socket(socket)
        }

        # LiveView's client sends _live_referer (the page navigated from) only
        # when live navigation swaps in a new LiveView; a page load sends none.
        # _mounts counts joins of the same view, so above 0 is a reconnect,
        # which is the same page view and isn't counted again.
        params = Phoenix.LiveView.get_connect_params(socket) || %{}
        live_navigation? = is_binary(params["_live_referer"]) and params["_mounts"] in [0, nil]

        socket
        |> Phoenix.Component.assign(:analytics_skip_next, not live_navigation?)
        |> Phoenix.LiveView.attach_hook(:analytics, :handle_params, fn _params, uri, socket ->
          if socket.assigns.analytics_skip_next do
            {:cont, Phoenix.Component.assign(socket, :analytics_skip_next, false)}
          else
            Analytics.track_pageview(Map.put(reader, :url, uri))
            {:cont, socket}
          end
        end)
      else
        socket
      end

    {:cont, socket}
  end
end
