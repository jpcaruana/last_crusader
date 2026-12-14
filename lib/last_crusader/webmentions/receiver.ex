defmodule LastCrusader.Webmentions.Receiver do
  @moduledoc false
  import Ecto.Query
  alias LastCrusader.Repo
  alias LastCrusader.Webmentions.PublicAddress
  alias LastCrusader.Webmentions.ReceivedWebmention
  require Logger

  @doc """
  Stores a pending webmention and returns it.

  A webmention already received for the same source and target is reset to pending, as the spec treats it as an update,
  and its attempt number is incremented.
  """
  @spec accept(String.t(), String.t()) :: {:ok, ReceivedWebmention.t()}
  def accept(source, target) do
    record =
      Repo.insert!(%ReceivedWebmention{source: source, target: target},
        on_conflict: [set: [status: "pending"], inc: [attempt: 1]],
        conflict_target: [:source, :target],
        returning: true
      )

    {:ok, record}
  end

  @doc """
  Fetches the source and checks that it links to the target, then stores the result.

  The result is dropped when the webmention was received again since `webmention` was accepted.
  """
  @spec verify(ReceivedWebmention.t()) :: :ok
  def verify(%ReceivedWebmention{id: id, attempt: attempt, source: source, target: target}) do
    status = if links_to?(source, target), do: "valid", else: "invalid"

    from(r in ReceivedWebmention, where: r.id == ^id and r.attempt == ^attempt)
    |> Repo.update_all(set: [status: status])

    Logger.info("Webmention #{id} (#{source} -> #{target}) verified: #{status}")
    :ok
  end

  @max_redirects 3
  @redirect_statuses [301, 302, 303, 307, 308]

  defp links_to?(source, target) do
    case fetch(source, @max_redirects) do
      {:ok, body} ->
        case Floki.parse_document(body) do
          {:ok, document} ->
            document
            |> Floki.find("a[href], link[href]")
            |> Floki.attribute("href")
            |> Enum.member?(target)

          _ ->
            false
        end

      :error ->
        false
    end
  end

  # Redirects are followed by hand so that every hop goes through the internal address check.
  defp fetch(url, redirects_left) do
    with true <- PublicAddress.resolves_publicly?(url),
         {:ok, env} <- Tesla.get(Tesla.client([]), url) do
      handle_response(env, url, redirects_left)
    else
      _ -> :error
    end
  end

  defp handle_response(%Tesla.Env{status: status} = env, url, redirects_left)
       when status in @redirect_statuses and redirects_left > 0 do
    case Tesla.get_header(env, "location") do
      nil -> :error
      location -> fetch(url |> URI.merge(location) |> to_string(), redirects_left - 1)
    end
  end

  defp handle_response(%Tesla.Env{status: status, body: body}, _url, _redirects_left)
       when status in 200..299,
       do: {:ok, body}

  defp handle_response(_env, _url, _redirects_left), do: :error
end
