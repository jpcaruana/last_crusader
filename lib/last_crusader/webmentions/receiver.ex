defmodule LastCrusader.Webmentions.Receiver do
  @moduledoc false
  import Ecto.Query
  alias LastCrusader.Repo
  alias LastCrusader.Webmentions.SourceFetcher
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
        on_conflict: [set: [status: :pending], inc: [attempt: 1]],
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
    status = if safely_links_to?(source, target), do: :valid, else: :invalid

    from(r in ReceivedWebmention, where: r.id == ^id and r.attempt == ^attempt)
    |> Repo.update_all(set: [status: status])

    Logger.info("Webmention #{id} (#{source} -> #{target}) verified: #{status}")
    :ok
  end

  @doc """
  Verifies every webmention still pending, and waits for the results.

  Run at startup for the webmentions whose verification was lost with the previous run.
  """
  @spec verify_pending() :: :ok
  def verify_pending do
    pending = Repo.all(from(r in ReceivedWebmention, where: r.status == :pending))

    LastCrusader.TaskSupervisor
    |> Task.Supervisor.async_stream_nolink(pending, &verify/1,
      timeout: SourceFetcher.total_timeout() + 5_000,
      on_timeout: :kill_task
    )
    |> Stream.run()
  end

  # Anything going wrong while checking the source must still settle the webmention, not leave it pending.
  defp safely_links_to?(source, target) do
    links_to?(source, target)
  rescue
    error ->
      Logger.warning("Webmention check of #{source} failed: #{Exception.message(error)}")
      false
  end

  defp links_to?(source, target) do
    with {:ok, body, final_url} <- SourceFetcher.fetch_following(source),
         {:ok, document} <- Floki.parse_document(body) do
      normalized_target = normalize(target)
      base_url = base_url(document, final_url)

      document
      |> Floki.find("a[href], link[href]")
      |> Floki.attribute("href")
      |> Enum.any?(&(absolute_link(&1, base_url) == normalized_target))
    else
      _ -> false
    end
  end

  # Relative links resolve against the page's <base href>, itself relative to the URL the page was
  # actually served from.
  defp base_url(document, page_url) do
    with [href | _] <- document |> Floki.find("base[href]") |> Floki.attribute("href"),
         {:ok, base} <- URI.new(href) do
      page_url |> URI.merge(base) |> to_string()
    else
      _ -> page_url
    end
  end

  # Links are compared without fragment and with a lowercase host.
  defp absolute_link(href, base_url) do
    case URI.new(href) do
      {:ok, link} -> base_url |> URI.merge(link) |> to_string() |> normalize()
      {:error, _} -> nil
    end
  end

  defp normalize(url) do
    uri = URI.parse(url)
    to_string(%{uri | host: uri.host && String.downcase(uri.host), fragment: nil})
  end
end
