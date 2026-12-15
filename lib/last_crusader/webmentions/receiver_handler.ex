defmodule LastCrusader.Webmentions.ReceiverHandler do
  @moduledoc false
  use Plug.Builder
  alias LastCrusader.Webmentions.PublicAddress
  alias LastCrusader.Webmentions.Receiver

  plug(LastCrusader.Plug.RateLimit)
  plug(:receive_webmention)

  @doc "Handles POST /webmention: validates source/target, stores a pending record, triggers async verification."
  @spec receive_webmention(Plug.Conn.t(), Plug.opts()) :: Plug.Conn.t()
  def receive_webmention(conn, _opts) do
    source = conn.params["source"]
    target = conn.params["target"]

    if acceptable?(source, target) do
      {:ok, webmention} = Receiver.accept(source, target)

      Task.Supervisor.start_child(LastCrusader.TaskSupervisor, fn ->
        Receiver.verify(webmention)
      end)

      send_resp(conn, 202, "Accepted")
    else
      send_resp(conn, 400, "Bad Request: invalid source or target")
    end
  end

  defp acceptable?(source, target) do
    valid_url?(source) and valid_url?(target) and source != target and
      on_this_site?(target)
  end

  defp valid_url?(url) when not is_binary(url), do: false

  defp valid_url?(url) do
    case URI.parse(url) do
      %URI{scheme: scheme} when scheme in ["http", "https"] -> true
      _ -> false
    end
  end

  defp on_this_site?(target),
    do: PublicAddress.host(target) == PublicAddress.host(Application.get_env(:last_crusader, :me))
end
