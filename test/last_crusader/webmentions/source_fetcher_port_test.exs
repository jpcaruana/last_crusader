defmodule LastCrusader.Webmentions.SourceFetcherPortTest do
  # Changes the fetch config: must not run alongside the async fetcher tests.
  use ExUnit.Case, async: false
  alias LastCrusader.Test.SourceServer
  alias LastCrusader.Webmentions.SourceFetcher

  setup do
    config = Application.fetch_env!(:last_crusader, :webmention_fetch)
    Application.put_env(:last_crusader, :webmention_fetch, Keyword.delete(config, :allowed_ports))
    on_exit(fn -> Application.put_env(:last_crusader, :webmention_fetch, config) end)
  end

  test "refuses a source on a port other than 80 and 443" do
    port = SourceServer.port(start_supervised!(SourceServer))

    assert {:error, :forbidden_port} = SourceFetcher.fetch("http://blog.test:#{port}/links")
  end
end
