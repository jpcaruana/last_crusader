defmodule LastCrusader.Webmentions.PublicAddress do
  @moduledoc false
  import Bitwise

  @internal_ipv4 [
    {{0, 0, 0, 0}, 8},
    {{10, 0, 0, 0}, 8},
    {{100, 64, 0, 0}, 10},
    {{127, 0, 0, 0}, 8},
    {{169, 254, 0, 0}, 16},
    {{172, 16, 0, 0}, 12},
    {{192, 0, 0, 0}, 24},
    {{192, 0, 2, 0}, 24},
    {{192, 168, 0, 0}, 16},
    {{198, 18, 0, 0}, 15},
    {{198, 51, 100, 0}, 24},
    {{203, 0, 113, 0}, 24},
    {{224, 0, 0, 0}, 4},
    {{240, 0, 0, 0}, 4}
  ]

  @internal_ipv6 [
    {{0xFC00, 0, 0, 0, 0, 0, 0, 0}, 7},
    {{0xFE80, 0, 0, 0, 0, 0, 0, 0}, 10},
    {{0xFF00, 0, 0, 0, 0, 0, 0, 0}, 8},
    {{0x2001, 0xDB8, 0, 0, 0, 0, 0, 0}, 32}
  ]

  # IPv4-compatible (::/96), IPv4-mapped (::ffff:0:0/96) and NAT64 (64:ff9b::/96)
  # addresses carry an IPv4 address in their last 32 bits.
  @ipv4_embedding_ipv6 [
    {{0, 0, 0, 0, 0, 0, 0, 0}, 96},
    {{0, 0, 0, 0, 0, 0xFFFF, 0, 0}, 96},
    {{0x64, 0xFF9B, 0, 0, 0, 0, 0, 0}, 96}
  ]

  @doc "False when the URL's host is localhost or an internal IP literal. Hostnames are not resolved."
  @spec public_url?(String.t()) :: boolean()
  def public_url?(url) do
    host = host(url)

    cond do
      host == "localhost" or String.ends_with?(host, ".localhost") -> false
      ip = parse_ip(host) -> public_ip?(ip)
      true -> true
    end
  end

  @doc """
  Like `public_url?/1`, but also resolves a hostname: true only when it resolves, and only to public addresses.

  A host whose DNS changes between this check and the actual connection is not caught.
  """
  @spec resolves_publicly?(String.t()) :: boolean()
  def resolves_publicly?(url) do
    host = host(url)
    public_url?(url) and (parse_ip(host) != nil or resolves_to_public_addresses?(host))
  end

  defp resolves_to_public_addresses?(host) do
    case resolver().resolve(host) do
      [] -> false
      addresses -> Enum.all?(addresses, &public_ip?/1)
    end
  end

  defp resolver,
    do: Application.get_env(:last_crusader, :host_resolver, LastCrusader.Webmentions.DnsResolver)

  @doc "False when the IP address is loopback, private, link-local, reserved or multicast."
  @spec public_ip?(:inet.ip_address()) :: boolean()
  def public_ip?(ip = {_, _, _, _}),
    do: not Enum.any?(@internal_ipv4, &in_range?(ip, &1))

  def public_ip?(ip = {_, _, _, _, _, _, high, low}) do
    cond do
      Enum.any?(@ipv4_embedding_ipv6, &in_range?(ip, &1)) ->
        public_ip?({high >>> 8, high &&& 0xFF, low >>> 8, low &&& 0xFF})

      Enum.any?(@internal_ipv6, &in_range?(ip, &1)) ->
        false

      true ->
        true
    end
  end

  defp host(url) do
    url
    |> URI.parse()
    |> Map.get(:host)
    |> to_string()
    |> String.downcase()
    |> String.trim_trailing(".")
  end

  defp parse_ip(host) do
    case :inet.parse_strict_address(to_charlist(host)) do
      {:ok, ip} -> ip
      {:error, _} -> nil
    end
  end

  defp in_range?(ip, {network, prefix}) when tuple_size(ip) == tuple_size(network) do
    shift = address_bits(ip) - prefix
    to_integer(ip) >>> shift == to_integer(network) >>> shift
  end

  defp in_range?(_ip, _range), do: false

  defp address_bits(ip) when tuple_size(ip) == 4, do: 32
  defp address_bits(_ip), do: 128

  defp to_integer(ip = {_, _, _, _}), do: fold(ip, 8)
  defp to_integer(ip), do: fold(ip, 16)

  defp fold(ip, width),
    do: ip |> Tuple.to_list() |> Enum.reduce(0, fn part, acc -> acc <<< width ||| part end)
end
