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
      assert post_webmention("target=https://mysite.com/note/1").status == 400
    end

    test "missing target returns 400" do
      assert post_webmention("source=https://example.com/post").status == 400
    end

    test "both missing returns 400" do
      assert post_webmention("").status == 400
    end

    test "valid source and target returns 202" do
      conn = post_webmention("source=https://example.com/post&target=https://mysite.com/note/1")

      assert conn.status == 202
    end
  end
end
