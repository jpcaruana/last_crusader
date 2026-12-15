defmodule LastCrusader.Test.AddressPolicy do
  @moduledoc """
  Address policy for tests: also allows the loopback address on any port, where
  `LastCrusader.Test.SourceServer` listens.

  Resolves `*.test` to the loopback address, `*.internal.example` to a private address,
  `crash.test` by raising, and nothing else.
  """
  @behaviour LastCrusader.Webmentions.AddressPolicy
  alias LastCrusader.Webmentions.PublicAddress

  @impl true
  def resolve("crash.test"), do: raise("resolver crash")

  def resolve(host) do
    cond do
      String.ends_with?(host, ".test") -> [{127, 0, 0, 1}]
      String.ends_with?(host, ".internal.example") -> [{10, 0, 0, 1}]
      true -> []
    end
  end

  @impl true
  def allowed_ip?(ip), do: ip == {127, 0, 0, 1} or PublicAddress.public_ip?(ip)

  @impl true
  def allowed_port?(_port), do: true
end
