defmodule LastCrusader.Webmentions.SourceFetcherTest do
  use ExUnit.Case, async: true
  alias LastCrusader.Test.SourceServer
  alias LastCrusader.Webmentions.SourceFetcher

  setup do
    %{port: SourceServer.port(start_supervised!(SourceServer))}
  end

  test "connects to the resolved address and sends the requested host name", %{port: port} do
    assert {:ok, %{status: 200, body: body}} =
             SourceFetcher.fetch("http://blog.test:#{port}/host")

    assert body == "blog.test:#{port}"
  end

  test "refuses a host resolving to an internal address without connecting" do
    assert {:error, :forbidden_address} = SourceFetcher.fetch("http://blog.internal.example/post")
  end

  test "gives up on a server slower than the configured timeout", %{port: port} do
    {elapsed, result} = :timer.tc(fn -> SourceFetcher.fetch("http://blog.test:#{port}/slow") end)

    assert {:error, _} = result
    assert elapsed < 1_000_000
  end

  test "gives up on a body announced larger than the configured maximum", %{port: port} do
    assert {:error, :body_too_large} = SourceFetcher.fetch("http://blog.test:#{port}/huge")
  end

  test "gives up on a chunked body growing past the configured maximum", %{port: port} do
    assert {:error, :body_too_large} =
             SourceFetcher.fetch("http://blog.test:#{port}/huge-chunked")
  end
end
