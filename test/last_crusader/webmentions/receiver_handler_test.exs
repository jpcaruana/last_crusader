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

    test "a source that is not a string returns 400" do
      conn =
        post_webmention("source[]=https://example.com/post&target=https://some.url.fr/note/1")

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

    test "a target host differing from the site's only by case returns 202" do
      conn = post_webmention("source=https://example.com/post&target=https://Some.URL.fr/note/1")

      assert conn.status == 202
    end

    test "valid source and target returns 202" do
      conn = post_webmention("source=https://example.com/post&target=https://some.url.fr/note/1")

      assert conn.status == 202
    end
  end

  describe "POST /webmention rate limit" do
    setup do
      previous = Application.fetch_env!(:last_crusader, :webmention_rate_limit)
      Application.put_env(:last_crusader, :webmention_rate_limit, limit: 10, window_ms: 60_000)
      on_exit(fn -> Application.put_env(:last_crusader, :webmention_rate_limit, previous) end)
    end

    defp post_from(forwarded_for) do
      conn(:post, "/webmention", "")
      |> put_req_header("content-type", "application/x-www-form-urlencoded")
      |> put_req_header("x-forwarded-for", forwarded_for)
      |> LastCrusader.Router.call(@opts)
    end

    test "the 11th request in a window from the same client IP returns 429" do
      for _ <- 1..10, do: assert(post_from("198.51.100.1").status == 400)

      assert post_from("198.51.100.1").status == 429
    end

    test "another client IP is not limited" do
      for _ <- 1..11, do: post_from("198.51.100.2")

      assert post_from("198.51.100.3").status == 400
    end

    test "the client IP is the rightmost X-Forwarded-For entry, so spoofed entries do not help" do
      for n <- 1..10, do: post_from("203.0.113.#{n}, 198.51.100.4")

      assert post_from("203.0.113.99, 198.51.100.4").status == 429
    end

    test "without X-Forwarded-For, the client IP is the connection's remote IP" do
      post = fn ->
        conn(:post, "/webmention", "")
        |> put_req_header("content-type", "application/x-www-form-urlencoded")
        |> Map.put(:remote_ip, {198, 51, 100, 5})
        |> LastCrusader.Router.call(@opts)
      end

      for _ <- 1..10, do: post.()

      assert post.().status == 429
      assert post_from("198.51.100.6").status == 400
    end

    test "X-Forwarded-For is ignored when the request does not come from a trusted proxy" do
      post = fn n ->
        conn(:post, "/webmention", "")
        |> put_req_header("content-type", "application/x-www-form-urlencoded")
        |> put_req_header("x-forwarded-for", "203.0.113.#{n}")
        |> Map.put(:remote_ip, {198, 51, 100, 10})
        |> LastCrusader.Router.call(@opts)
      end

      for n <- 1..10, do: post.(n)

      assert post.(11).status == 429
    end

    test "IPv6 clients of the same /64 share one budget" do
      for n <- 1..10, do: post_from("2001:db8:1:2::#{n}")

      assert post_from("2001:db8:1:2:ffff::1").status == 429
      assert post_from("2001:db8:1:3::1").status == 400
    end

    test "IPv4-mapped clients are counted per IPv4 address" do
      for n <- 21..31, do: assert(post_from("::ffff:198.51.100.#{n}").status == 400)
    end

    test "a trusted proxy seen as an IPv4-mapped address stays trusted" do
      post = fn n ->
        conn(:post, "/webmention", "")
        |> put_req_header("content-type", "application/x-www-form-urlencoded")
        |> put_req_header("x-forwarded-for", "198.51.100.#{n}")
        |> Map.put(:remote_ip, {0, 0, 0, 0, 0, 0xFFFF, 0x7F00, 1})
        |> LastCrusader.Router.call(@opts)
      end

      for n <- 41..51, do: assert(post.(n).status == 400)
    end
  end
end
