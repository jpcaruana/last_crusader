defmodule LastCrusader.Test.SourceServer do
  @moduledoc false
  import Plug.Conn

  @target "https://some.url.fr/note/1"

  @doc "Child spec of a local server playing webmention sources; get its port with `port/1`."
  @spec child_spec(term()) :: Supervisor.child_spec()
  def child_spec(_arg),
    do: Bandit.child_spec(plug: __MODULE__, ip: :loopback, port: 0, startup_log: false)

  @doc "Port the server started from `child_spec/1` listens on."
  @spec port(pid()) :: :inet.port_number()
  def port(server) do
    {:ok, {_ip, port}} = ThousandIsland.listener_info(server)
    port
  end

  @doc false
  def init(opts), do: opts

  @doc false
  def call(conn, _opts), do: respond(conn, conn.request_path)

  defp respond(conn, "/links"), do: send_resp(conn, 200, ~s(<a href="#{@target}">link</a>))
  defp respond(conn, "/nolink"), do: send_resp(conn, 200, "<p>No links here</p>")
  defp respond(conn, "/host"), do: send_resp(conn, 200, conn |> get_req_header("host") |> hd())
  defp respond(conn, "/moved"), do: redirect(conn, 301, "/links")

  defp respond(conn, "/fragment"),
    do: send_resp(conn, 200, ~s(<a href="#{@target}#comments">link</a>))

  defp respond(conn, "/uppercase-host"),
    do: send_resp(conn, 200, ~s(<a href="https://SOME.URL.fr/note/1">link</a>))

  defp respond(conn, "/with-base"),
    do: send_resp(conn, 200, ~s(<base href="https://some.url.fr/note/"><a href="1">link</a>))

  defp respond(conn, "/moved-to-sub"), do: redirect(conn, 301, "/sub/relative")
  defp respond(conn, "/sub/relative"), do: send_resp(conn, 200, ~s(<a href="note/1">link</a>))

  defp respond(conn, "/redirect-internal"),
    do: redirect(conn, 302, "http://169.254.169.254/latest/meta-data/")

  defp respond(conn, "/hop/4"), do: respond(conn, "/links")

  defp respond(conn, "/hop/" <> n),
    do: redirect(conn, 302, "/hop/#{String.to_integer(n) + 1}")

  defp respond(conn, "/sleepy/4"), do: respond(conn, "/links")

  defp respond(conn, "/sleepy/" <> n) do
    Process.sleep(500)
    redirect(conn, 302, "/sleepy/#{String.to_integer(n) + 1}")
  end

  defp respond(conn, "/slow") do
    Process.sleep(3_000)
    send_resp(conn, 200, "too late")
  end

  defp respond(conn, "/huge"), do: send_resp(conn, 200, String.duplicate("a", 10_000))

  defp respond(conn, "/huge-chunked") do
    conn = send_chunked(conn, 200)

    Enum.reduce_while(1..10, conn, fn _, conn ->
      case chunk(conn, String.duplicate("a", 1_000)) do
        {:ok, conn} -> {:cont, conn}
        {:error, _} -> {:halt, conn}
      end
    end)
  end

  defp redirect(conn, status, location),
    do: conn |> put_resp_header("location", location) |> send_resp(status, "")
end
