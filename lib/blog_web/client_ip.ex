defmodule BlogWeb.ClientIP do
  @moduledoc """
  Finds the IP address of the reader behind a LiveView socket or request.

  By default this is the address of the connection itself. Behind a reverse
  proxy that address is the proxy's, the same for every reader, so set
  `CLIENT_IP_HEADER` (for example `x-forwarded-for`) to the header the proxy
  sets. Only headers starting with `x-` reach a LiveView. The last address in
  the header is used: it is the one the proxy added, while earlier ones came
  from the client and can be forged.

  Never set the header without a proxy in front: anyone could then pick
  their own address.
  """
  import Phoenix.LiveView, only: [get_connect_info: 2]

  @doc """
  The reader's IP as a string, or `nil` if it can't be found. Call it from
  `mount/3`, the only place connect info is available.
  """
  @spec from_socket(Phoenix.LiveView.Socket.t()) :: String.t() | nil
  def from_socket(socket) do
    from_header(get_connect_info(socket, :x_headers)) ||
      from_peer(get_connect_info(socket, :peer_data))
  end

  @doc """
  The reader's IP for a plain HTTP request, by the same rules as
  `from_socket/1`: the configured proxy header if set, else the connection.
  """
  @spec from_conn(Plug.Conn.t()) :: String.t() | nil
  def from_conn(%Plug.Conn{} = conn) do
    from_header(conn.req_headers) || from_peer(%{address: conn.remote_ip})
  end

  defp from_header(headers) when is_list(headers) do
    with name when is_binary(name) <- Application.get_env(:blog, :client_ip_header),
         {_, value} <- List.keyfind(headers, name, 0),
         last when last != "" <- value |> String.split(",") |> List.last() |> String.trim() do
      last
    else
      _ -> nil
    end
  end

  defp from_header(_headers), do: nil

  defp from_peer(%{address: address}), do: address |> :inet.ntoa() |> to_string()
  defp from_peer(_peer), do: nil
end
