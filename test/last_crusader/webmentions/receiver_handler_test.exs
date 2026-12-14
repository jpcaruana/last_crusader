defmodule LastCrusader.Webmentions.ReceiverHandlerTest do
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

  defp post_webmention(body) do
    conn(:post, "/webmention", body)
    |> put_req_header("content-type", "application/x-www-form-urlencoded")
    |> LastCrusader.Router.call(@opts)
  end

  describe "POST /webmention" do
    test "missing source returns 400" do
      assert post_webmention("target=https://some.url.fr/note/1").status == 400
    end

    test "missing target returns 400" do
      assert post_webmention("source=https://example.com/post").status == 400
    end

    test "both missing returns 400" do
      assert post_webmention("").status == 400
    end

    test "target outside this site returns 400" do
      conn =
        post_webmention("source=https://example.com/post&target=https://elsewhere.com/note/1")

      assert conn.status == 400
    end

    test "source equal to target returns 400" do
      conn =
        post_webmention("source=https://some.url.fr/note/1&target=https://some.url.fr/note/1")

      assert conn.status == 400
    end

    for source <- [
          "http://localhost/post",
          "http://127.0.0.1/post",
          "http://10.0.0.1/post",
          "http://172.16.0.1/post",
          "http://192.168.1.1/post",
          "http://169.254.169.254/latest/meta-data/",
          "http://0.0.0.0/post",
          "http://[::1]/post",
          "http://[fd00::1]/post",
          "http://[fe80::1]/post",
          "http://[::ffff:127.0.0.1]/post"
        ] do
      test "internal source #{source} returns 400" do
        conn = post_webmention("source=#{unquote(source)}&target=https://some.url.fr/note/1")

        assert conn.status == 400
      end
    end

    test "valid source and target returns 202" do
      conn = post_webmention("source=https://example.com/post&target=https://some.url.fr/note/1")

      assert conn.status == 202
    end
  end
end
