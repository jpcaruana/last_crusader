defmodule LastCrusader.Webmentions.ReceiverHandler do
  @moduledoc false
  alias LastCrusader.Webmentions.Receiver
  import Plug.Conn

  @doc "Handles POST /webmention: validates source/target, stores a pending record, triggers async verification."
  @spec receive_webmention(Plug.Conn.t()) :: Plug.Conn.t()
  def receive_webmention(conn) do
    source = conn.params["source"]
    target = conn.params["target"]

    if acceptable?(source, target) do
      {:ok, id} = Receiver.accept(source, target)

      Task.Supervisor.start_child(LastCrusader.TaskSupervisor, fn ->
        Receiver.verify(id, source, target)
      end)

      send_resp(conn, 202, "Accepted")
    else
      send_resp(conn, 400, "Bad Request: invalid source or target")
    end
  end

  defp acceptable?(source, target) do
    valid_url?(source) and valid_url?(target) and source != target and
      on_this_site?(target) and public_host?(source)
  end

  defp valid_url?(nil), do: false

  defp valid_url?(url) do
    case URI.parse(url) do
      %URI{scheme: scheme} when scheme in ["http", "https"] -> true
      _ -> false
    end
  end

  defp on_this_site?(target) do
    URI.parse(target).host == URI.parse(Application.get_env(:last_crusader, :me)).host
  end

  # Only IP literals and localhost are checked: a public hostname resolving to
  # an internal address still passes.
  defp public_host?(url) do
    case URI.parse(url).host do
      "localhost" -> false
      host -> host |> to_charlist() |> :inet.parse_address() |> public_address?()
    end
  end

  defp public_address?({:error, :einval}), do: true
  defp public_address?({:ok, {0, _, _, _}}), do: false
  defp public_address?({:ok, {10, _, _, _}}), do: false
  defp public_address?({:ok, {127, _, _, _}}), do: false
  defp public_address?({:ok, {169, 254, _, _}}), do: false
  defp public_address?({:ok, {172, b, _, _}}) when b in 16..31, do: false
  defp public_address?({:ok, {192, 168, _, _}}), do: false

  defp public_address?({:ok, {0, 0, 0, 0, 0, 0xFFFF, high, low}}),
    do: public_address?({:ok, {div(high, 256), rem(high, 256), div(low, 256), rem(low, 256)}})

  defp public_address?({:ok, {0, 0, 0, 0, 0, 0, 0, a}}) when a in [0, 1], do: false
  defp public_address?({:ok, {a, _, _, _, _, _, _, _}}) when a in 0xFC00..0xFDFF, do: false
  defp public_address?({:ok, {a, _, _, _, _, _, _, _}}) when a in 0xFE80..0xFEBF, do: false
  defp public_address?({:ok, _address}), do: true
end
