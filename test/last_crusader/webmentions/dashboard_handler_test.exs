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

  defp get_dashboard(path) do
    conn(:get, path) |> LastCrusader.Router.call(@opts)
  end

  defp valid_token, do: Application.fetch_env!(:last_crusader, :webmention_viewer_token)

  describe "GET /webmentions" do
    test "no token returns 401" do
      assert get_dashboard("/webmentions").status == 401
    end

    test "wrong token returns 401" do
      assert get_dashboard("/webmentions?token=wrong-token").status == 401
    end

    test "correct token with empty DB returns 200 HTML" do
      conn = get_dashboard("/webmentions?token=#{valid_token()}")

      assert conn.status == 200
      assert get_resp_header(conn, "content-type") == ["text/html; charset=utf-8"]
    end

    test "correct token with records returns 200 HTML containing source/target/status" do
      Repo.insert!(%ReceivedWebmention{
        source: "https://example.com/post",
        target: "https://mysite.com/note/1",
        status: "valid"
      })

      conn = get_dashboard("/webmentions?token=#{valid_token()}")

      assert conn.status == 200
      assert conn.resp_body =~ "https://example.com/post"
      assert conn.resp_body =~ "https://mysite.com/note/1"
      assert conn.resp_body =~ "valid"
    end
  end
end
