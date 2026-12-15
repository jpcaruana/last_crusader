defmodule LastCrusader.Plug.RateLimit do
  @moduledoc """
  Answers 429 to clients above the limit of `LastCrusader.Webmentions.RateLimiter`, keyed by `conn.remote_ip`.

  IPv6 clients are counted per /64, as a single client usually holds a whole /64.
  """
  @behaviour Plug
  import Plug.Conn
  alias LastCrusader.Webmentions.RateLimiter

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    if RateLimiter.allow?(key(conn.remote_ip)),
      do: conn,
      else: conn |> send_resp(429, "Too Many Requests") |> halt()
  end

  defp key({a, b, c, d, _, _, _, _}), do: {a, b, c, d, 0, 0, 0, 0}
  defp key(ip), do: ip
end
