defmodule LastCrusader.Plug.RemoteIp do
  @moduledoc """
  Sets `conn.remote_ip` to the client's address when the request comes through a trusted reverse proxy.

  The client is then the rightmost `X-Forwarded-For` entry, the one the proxy appended: entries to its
  left come from the client and can be forged. From any other peer, the header is ignored.
  Trusted proxies are configured with `config :last_crusader, trusted_proxies: [...]` (loopback by default).
  IPv4-mapped IPv6 addresses (`::ffff:a.b.c.d`, as dual-stack sockets show IPv4 peers) become IPv4.
  """
  @behaviour Plug
  import Plug.Conn

  @default_trusted_proxies [{127, 0, 0, 1}, {0, 0, 0, 0, 0, 0, 0, 1}]

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    peer = unmap(conn.remote_ip)
    trusted = Application.get_env(:last_crusader, :trusted_proxies, @default_trusted_proxies)

    with true <- peer in trusted,
         [_ | _] = headers <- get_req_header(conn, "x-forwarded-for"),
         address = headers |> List.last() |> String.split(",") |> List.last() |> String.trim(),
         {:ok, client} <- :inet.parse_strict_address(to_charlist(address)) do
      %{conn | remote_ip: unmap(client)}
    else
      _ -> %{conn | remote_ip: peer}
    end
  end

  defp unmap(ip = {0, 0, 0, 0, 0, 0xFFFF, _, _}), do: :inet.ipv4_mapped_ipv6_address(ip)
  defp unmap(ip), do: ip
end
