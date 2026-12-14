defmodule LastCrusader.Webmentions.Receiver do
  @moduledoc false
  import Ecto.Query
  alias LastCrusader.Repo
  alias LastCrusader.Webmentions.ReceivedWebmention
  require Logger

  @doc """
  Stores a pending webmention and returns {:ok, id}.

  A webmention already received for the same source and target is reset to pending, as the spec treats it as an update.
  """
  @spec accept(String.t(), String.t()) :: {:ok, integer()}
  def accept(source, target) do
    record =
      Repo.insert!(%ReceivedWebmention{source: source, target: target},
        on_conflict: {:replace, [:status]},
        conflict_target: [:source, :target]
      )

    {:ok, record.id}
  end

  @doc "Fetches source and verifies it links to target; updates the record status accordingly."
  @spec verify(integer(), String.t(), String.t()) :: :ok
  def verify(id, source, target) do
    status = if Webmentions.is_valid_mention(source, target), do: "valid", else: "invalid"

    from(r in ReceivedWebmention, where: r.id == ^id)
    |> Repo.update_all(set: [status: status])

    Logger.info("Webmention #{id} (#{source} -> #{target}) verified: #{status}")
    :ok
  end
end
