defmodule LastCrusader.Test.StaticHostResolver do
  @moduledoc false

  @doc "Resolves hosts ending in `.internal.example` to a private address, and any other host to a public one."
  @spec resolve(String.t()) :: [:inet.ip_address()]
  def resolve(host) do
    if String.ends_with?(host, ".internal.example"),
      do: [{10, 0, 0, 1}],
      else: [{93, 184, 216, 34}]
  end
end
