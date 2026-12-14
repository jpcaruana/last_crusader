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
    status = if safely_links_to?(source, target), do: "valid", else: "invalid"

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
    pending = Repo.all(from(r in ReceivedWebmention, where: r.status == "pending"))

    LastCrusader.TaskSupervisor
    |> Task.Supervisor.async_stream_nolink(pending, &verify/1,
      timeout: SourceFetcher.total_timeout() + 5_000,
      on_timeout: :kill_task
    )
    |> Stream.run()
  end

  @max_redirects 3
  @redirect_statuses [301, 302, 303, 307, 308]

  # Anything going wrong while checking the source must still settle the webmention, not leave it pending.
  defp safely_links_to?(source, target) do
    links_to?(source, target)
  rescue
    error ->
      Logger.warning("Webmention check of #{source} failed: #{Exception.message(error)}")
      false
  end

  defp links_to?(source, target) do
    case fetch(source, @max_redirects, SourceFetcher.check_deadline()) do
      {:ok, body, final_url} ->
        case Floki.parse_document(body) do
          {:ok, document} ->
            document
            |> Floki.find("a[href], link[href]")
            |> Floki.attribute("href")
            |> Enum.any?(&(absolute_link(&1, final_url) == normalize(target)))

          _ ->
            false
        end

      :error ->
        false
    end
  end

  # Redirects are followed here rather than by the fetcher, so that every hop goes through its address check.
  defp fetch(url, redirects_left, deadline) do
    case SourceFetcher.fetch(url, deadline) do
      {:ok, response} -> handle_response(response, url, redirects_left, deadline)
      {:error, _reason} -> :error
    end
  end

  defp handle_response(%{status: status, headers: headers}, url, redirects_left, deadline)
       when status in @redirect_statuses and redirects_left > 0 do
    case List.keyfind(headers, "location", 0) do
      {_, location} ->
        fetch(url |> URI.merge(location) |> to_string(), redirects_left - 1, deadline)

      nil ->
        :error
    end
  end

  defp handle_response(%{status: status, body: body}, url, _redirects_left, _deadline)
       when status in 200..299,
       do: {:ok, body, url}

  defp handle_response(_response, _url, _redirects_left, _deadline), do: :error

  # Links are compared without fragment and with a lowercase host, after resolving relative ones
  # against the URL the page was actually served from.
  defp absolute_link(href, page_url) do
    case URI.new(href) do
      {:ok, link} -> page_url |> URI.merge(link) |> to_string() |> normalize()
      {:error, _} -> nil
    end
  end

  defp normalize(url) do
    uri = URI.parse(url)
    to_string(%{uri | host: uri.host && String.downcase(uri.host), fragment: nil})
  end
end
