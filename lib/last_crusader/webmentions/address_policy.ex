defmodule LastCrusader.Webmentions.AddressPolicy do
  @moduledoc """
  Decides where webmention sources may be fetched from: how hosts resolve, and which addresses and
  ports are allowed.

  This module is the policy used in production: real DNS, public addresses only, ports 80 and 443.
  Another implementation can be configured with `config :last_crusader, :webmention_address_policy`.
  """

  @doc "Every address the host resolves to."
  @callback resolve(String.t()) :: [:inet.ip_address()]

  @doc "Whether a source may be fetched from this address."
  @callback allowed_ip?(:inet.ip_address()) :: boolean()

  @doc "Whether a source may be fetched from this port."
  @callback allowed_port?(:inet.port_number()) :: boolean()

  @behaviour __MODULE__

  @dns_timeout 5_000

  @doc "The configured policy module."
  @spec current() :: module()
  def current, do: Application.get_env(:last_crusader, :webmention_address_policy, __MODULE__)

  @impl true
  def resolve(host) do
    name = to_charlist(host)

    [:inet, :inet6]
    |> Task.async_stream(&:inet.getaddrs(name, &1, @dns_timeout), timeout: @dns_timeout + 1_000)
    |> Enum.flat_map(fn
      {:ok, {:ok, addresses}} -> addresses
      _ -> []
    end)
  end

  @impl true
  def allowed_ip?(ip), do: LastCrusader.Webmentions.PublicAddress.public_ip?(ip)

  # Other ports could reach services that only trust the server itself, on its own public address.
  @impl true
  def allowed_port?(port), do: port in [80, 443]
end
