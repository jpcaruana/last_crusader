defmodule LastCrusader.Test.StaticHostResolver do
  @moduledoc false

  @doc """
  Resolves `*.test` to the loopback address where `LastCrusader.Test.SourceServer` listens,
  `*.internal.example` to a private address, `crash.test` by raising, and nothing else.
  """
  @spec resolve(String.t()) :: [:inet.ip_address()]
  def resolve("crash.test"), do: raise("resolver crash")

  def resolve(host) do
    cond do
      String.ends_with?(host, ".test") -> [{127, 0, 0, 1}]
      String.ends_with?(host, ".internal.example") -> [{10, 0, 0, 1}]
      true -> []
    end
  end
end
