defmodule LastCrusader.Webmentions.DashboardHandlerTest do
  use ExUnit.Case, async: false
  import Plug.Test
  import Plug.Conn
  alias LastCrusader.Webmentions.ReceivedWebmention
  alias LastCrusader.Repo

  @opts LastCrusader.Router.init([])

  setup do
    Repo.delete_all(ReceivedWebmention)
    :ok
  end

  defp get_dashboard(password \\ nil) do
    conn(:get, "/webmentions")
    |> with_password(password)
    |> LastCrusader.Router.call(@opts)
  end

  defp with_password(conn, nil), do: conn

  defp with_password(conn, password),
    do: put_req_header(conn, "authorization", Plug.BasicAuth.encode_basic_auth("admin", password))

  defp valid_token, do: Application.fetch_env!(:last_crusader, :webmention_viewer_token)

  describe "GET /webmentions" do
    test "no credentials returns 401 and asks for basic auth" do
      conn = get_dashboard()

      assert conn.status == 401
      assert [~s(Basic realm="Webmentions")] = get_resp_header(conn, "www-authenticate")
    end

    test "token in the query string is not accepted" do
      conn = conn(:get, "/webmentions?token=#{valid_token()}") |> LastCrusader.Router.call(@opts)

      assert conn.status == 401
    end

    test "returns 401 when no viewer token is configured" do
      token = valid_token()
      Application.delete_env(:last_crusader, :webmention_viewer_token)
      on_exit(fn -> Application.put_env(:last_crusader, :webmention_viewer_token, token) end)

      assert get_dashboard("anything").status == 401
    end

    test "wrong password returns 401" do
      assert get_dashboard("wrong-token").status == 401
    end

    test "correct password with empty DB returns 200 HTML" do
      conn = get_dashboard(valid_token())

      assert conn.status == 200
      assert get_resp_header(conn, "content-type") == ["text/html; charset=utf-8"]
    end

    test "shows only the 100 most recent webmentions" do
      start = ~N[2026-01-01 00:00:00]

      Repo.insert_all(
        ReceivedWebmention,
        for n <- 1..101 do
          %{
            source: "https://example.com/post/#{n}",
            target: "https://some.url.fr/note/1",
            status: "valid",
            inserted_at: NaiveDateTime.add(start, n)
          }
        end
      )

      body = get_dashboard(valid_token()).resp_body

      assert body =~ "https://example.com/post/101</td>"
      assert body =~ "https://example.com/post/2</td>"
      refute body =~ "https://example.com/post/1</td>"
    end

    test "correct password with records returns 200 HTML containing source/target/status" do
      Repo.insert!(%ReceivedWebmention{
        source: "https://example.com/post",
        target: "https://mysite.com/note/1",
        status: "valid"
      })

      conn = get_dashboard(valid_token())

      assert conn.status == 200
      assert conn.resp_body =~ "https://example.com/post"
      assert conn.resp_body =~ "https://mysite.com/note/1"
      assert conn.resp_body =~ "valid"
    end
  end
end
