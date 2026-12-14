defmodule LastCrusader.Webmentions.DashboardHandler do
  @moduledoc false
  import Ecto.Query
  alias LastCrusader.Repo
  alias LastCrusader.Webmentions.ReceivedWebmention
  import Plug.Conn

  @max_rows 100

  @doc """
  Handles GET /webmentions: renders the most recent received webmentions as HTML.

  Protected by HTTP Basic auth: any user name, with the configured `webmention_viewer_token` as password.
  """
  @spec show(Plug.Conn.t()) :: Plug.Conn.t()
  def show(conn) do
    expected = Application.get_env(:last_crusader, :webmention_viewer_token)

    if authorized?(password(conn), expected) do
      records =
        Repo.all(from(r in ReceivedWebmention, order_by: [desc: r.inserted_at], limit: @max_rows))

      html = render(records)

      conn
      |> put_resp_content_type("text/html")
      |> send_resp(200, html)
    else
      Plug.BasicAuth.request_basic_auth(conn, realm: "Webmentions")
    end
  end

  defp password(conn) do
    case Plug.BasicAuth.parse_basic_auth(conn) do
      {_user, password} -> password
      :error -> nil
    end
  end

  defp authorized?(token, expected)
       when is_binary(token) and is_binary(expected) and expected != "",
       do: Plug.Crypto.secure_compare(token, expected)

  defp authorized?(_token, _expected), do: false

  defp render(records) do
    rows =
      Enum.map_join(records, "\n", fn r ->
        """
        <tr>
          <td>#{escape(r.source)}</td>
          <td>#{escape(r.target)}</td>
          <td>#{escape(r.status)}</td>
          <td>#{escape(to_string(r.inserted_at))}</td>
        </tr>
        """
      end)

    """
    <!DOCTYPE html>
    <html>
    <head><title>Received Webmentions</title></head>
    <body>
    <h1>Received Webmentions</h1>
    <table>
      <thead>
        <tr><th>Source</th><th>Target</th><th>Status</th><th>Date</th></tr>
      </thead>
      <tbody>
    #{rows}
      </tbody>
    </table>
    </body>
    </html>
    """
  end

  defp escape(nil), do: ""

  defp escape(str), do: Plug.HTML.html_escape(str)
end
