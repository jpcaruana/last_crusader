defmodule LastCrusader.Webmentions.ReceiverHandler do
  @moduledoc false
  alias LastCrusader.Webmentions.PublicAddress
  alias LastCrusader.Webmentions.RateLimiter
  alias LastCrusader.Webmentions.Receiver
  import Plug.Conn

  @doc "Handles POST /webmention: validates source/target, stores a pending record, triggers async verification."
  @spec receive_webmention(Plug.Conn.t()) :: Plug.Conn.t()
  def receive_webmention(conn) do
    if RateLimiter.allow?(client_ip(conn)) do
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

  defp valid_url?(nil), do: false

  defp valid_url?(url) do
    case URI.parse(url) do
      %URI{scheme: scheme} when scheme in ["http", "https"] -> true
      _ -> false
    end
  end

  defp on_this_site?(target) do
    URI.parse(target).host == URI.parse(Application.get_env(:last_crusader, :me)).host
  end

  # Behind the reverse proxy, the client is the rightmost X-Forwarded-For entry, the one the proxy appended:
  # entries to its left come from the client and can be forged.
  defp client_ip(conn) do
    case get_req_header(conn, "x-forwarded-for") do
      [] -> conn.remote_ip |> :inet.ntoa() |> to_string()
      headers -> headers |> List.last() |> String.split(",") |> List.last() |> String.trim()
    end
  end
end
