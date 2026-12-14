defmodule LastCrusader.Webmentions.DnsResolver do
  @moduledoc false

  @timeout 5_000

  @doc "Returns every IPv4 and IPv6 address the host resolves to, waiting at most 5 seconds per address family."
  @spec resolve(String.t()) :: [:inet.ip_address()]
  def resolve(host) do
    for family <- [:inet, :inet6],
        {:ok, addresses} <- [:inet.getaddrs(to_charlist(host), family, @timeout)],
        address <- addresses,
        do: address
  end
end
