defmodule LastCrusader.Webmentions.DnsResolver do
  @moduledoc false

  @doc "Returns every IPv4 and IPv6 address the host resolves to."
  @spec resolve(String.t()) :: [:inet.ip_address()]
  def resolve(host) do
    for family <- [:inet, :inet6],
        {:ok, addresses} <- [:inet.getaddrs(to_charlist(host), family)],
        address <- addresses,
        do: address
  end
end
