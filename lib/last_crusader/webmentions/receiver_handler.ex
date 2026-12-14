defmodule LastCrusader.Webmentions.ReceiverHandler do
  @moduledoc false
  alias LastCrusader.Webmentions.PublicAddress
  alias LastCrusader.Webmentions.RateLimiter
  alias LastCrusader.Webmentions.Receiver
  import Plug.Conn

  @doc "Handles POST /webmention: validates source/target, stores a pending record, triggers async verification."
  @spec receive_webmention(Plug.Conn.t()) :: Plug.Conn.t()
  def receive_webmention(conn) do
    if RateLimiter.allow?(rate_limit_key(client_ip(conn))) do
      handle_webmention(conn)
    else
      send_resp(conn, 429, "Too Many Requests")
    end
  end

  defp handle_webmention(conn) do
    source = conn.params["source"]
    target = conn.params["target"]

    if acceptable?(source, target) do
      {:ok, webmention} = Receiver.accept(source, target)

      Task.Supervisor.start_child(LastCrusader.TaskSupervisor, fn ->
        Receiver.verify(webmention)
      end)

      send_resp(conn, 202, "Accepted")
    else
      send_resp(conn, 400, "Bad Request: invalid source or target")
    end
  end

  defp acceptable?(source, target) do
    valid_url?(source) and valid_url?(target) and source != target and
      on_this_site?(target) and PublicAddress.public_url?(source)
  end

  defp valid_url?(url) when not is_binary(url), do: false

  defp valid_url?(url) do
    case URI.parse(url) do
      %URI{scheme: scheme} when scheme in ["http", "https"] -> true
      _ -> false
    end
  end

  defp on_this_site?(target), do: host(target) == host(Application.get_env(:last_crusader, :me))

  defp host(url), do: url |> URI.parse() |> Map.get(:host) |> to_string() |> String.downcase()

  @default_trusted_proxies [{127, 0, 0, 1}, {0, 0, 0, 0, 0, 0, 0, 1}]

  # Behind a trusted reverse proxy, the client is the rightmost X-Forwarded-For entry, the one the proxy
  # appended: entries to its left come from the client and can be forged. From anyone else, the header is ignored.
  defp client_ip(conn) do
    trusted = Application.get_env(:last_crusader, :trusted_proxies, @default_trusted_proxies)

    peer = unmap(conn.remote_ip)

    case {peer in trusted, get_req_header(conn, "x-forwarded-for")} do
      {true, [_ | _] = headers} ->
        address = headers |> List.last() |> String.split(",") |> List.last() |> String.trim()

        case :inet.parse_strict_address(to_charlist(address)) do
          {:ok, ip} -> unmap(ip)
          {:error, _} -> address
        end

      _ ->
        peer
    end
  end

  # Dual-stack sockets show IPv4 peers as IPv4-mapped IPv6 addresses (::ffff:a.b.c.d).
  defp unmap({0, 0, 0, 0, 0, 0xFFFF, high, low}),
    do:
      {Bitwise.bsr(high, 8), Bitwise.band(high, 0xFF), Bitwise.bsr(low, 8),
       Bitwise.band(low, 0xFF)}

  defp unmap(ip), do: ip

  # A single IPv6 client usually holds a whole /64.
  defp rate_limit_key({a, b, c, d, _, _, _, _}), do: {a, b, c, d, 0, 0, 0, 0}
  defp rate_limit_key(client), do: client
end
