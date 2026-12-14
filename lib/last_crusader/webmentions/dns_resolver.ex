defmodule LastCrusader.Webmentions.DnsResolver do
  @moduledoc false

  @timeout 5_000

  @doc "Returns every IPv4 and IPv6 address the host resolves to, waiting at most 5 seconds."
  @spec resolve(String.t()) :: [:inet.ip_address()]
  def resolve(host) do
    name = to_charlist(host)

    [:inet, :inet6]
    |> Task.async_stream(&:inet.getaddrs(name, &1, @timeout), timeout: @timeout + 1_000)
    |> Enum.flat_map(fn
      {:ok, {:ok, addresses}} -> addresses
      _ -> []
    end)
  end
end
