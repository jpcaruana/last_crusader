defmodule LastCrusader.Webmentions.ReceiverTest do
  use ExUnit.Case, async: false
  alias LastCrusader.Test.SourceServer
  alias LastCrusader.Webmentions.Receiver
  alias LastCrusader.Webmentions.ReceivedWebmention
  alias LastCrusader.Repo

  @source "https://example.com/post"
  @target "https://some.url.fr/note/1"

  setup do
    Repo.delete_all(ReceivedWebmention)
    :ok
  end

  describe "accept/2" do
    test "stores a pending record and returns it" do
      assert {:ok, %ReceivedWebmention{} = webmention} = Receiver.accept(@source, @target)

      record = Repo.get!(ReceivedWebmention, webmention.id)
      assert record.source == @source
      assert record.target == @target
      assert record.status == :pending
    end

    test "accepting the same source and target again resets the existing record to pending" do
      {:ok, %ReceivedWebmention{id: id}} = Receiver.accept(@source, @target)

      ReceivedWebmention
      |> Repo.get!(id)
      |> Ecto.Changeset.change(status: :valid)
      |> Repo.update!()

      assert {:ok, %ReceivedWebmention{id: ^id}} = Receiver.accept(@source, @target)
      assert Repo.aggregate(ReceivedWebmention, :count) == 1
      assert Repo.get!(ReceivedWebmention, id).status == :pending
    end
  end

  describe "verify/1" do
    setup do
      %{port: SourceServer.port(start_supervised!(SourceServer))}
    end

    defp verify_source(source) do
      {:ok, webmention} = Receiver.accept(source, @target)
      Receiver.verify(webmention)
      Repo.get!(ReceivedWebmention, webmention.id).status
    end

    test "marks the webmention valid when the source links to the target", %{port: port} do
      assert verify_source("http://blog.test:#{port}/links") == :valid
    end

    test "marks the webmention invalid when the source does not link to the target", %{port: port} do
      assert verify_source("http://blog.test:#{port}/nolink") == :invalid
    end

    test "ignores the fragment of the source's link", %{port: port} do
      assert verify_source("http://blog.test:#{port}/fragment") == :valid
    end

    test "ignores the case of the host in the source's link", %{port: port} do
      assert verify_source("http://blog.test:#{port}/uppercase-host") == :valid
    end

    test "resolves a relative link against the source's final URL", %{port: port} do
      {:ok, webmention} =
        Receiver.accept(
          "http://blog.test:#{port}/moved-to-sub",
          "http://blog.test:#{port}/sub/note/1"
        )

      Receiver.verify(webmention)

      assert Repo.get!(ReceivedWebmention, webmention.id).status == :valid
    end

    test "resolves a relative link against the page's base URL", %{port: port} do
      assert verify_source("http://blog.test:#{port}/with-base") == :valid
    end

    test "does not follow a redirect to an internal address", %{port: port} do
      assert verify_source("http://blog.test:#{port}/redirect-internal") == :invalid
    end

    for source <- ["http://10.0.0.1/post", "http://[::1]/post", "http://localhost/post"] do
      test "does not fetch the internal source #{source}" do
        assert verify_source(unquote(source)) == :invalid
      end
    end

    test "does not fetch a source whose host resolves to an internal address" do
      assert verify_source("http://blog.internal.example/post") == :invalid
    end

    test "follows a relative redirect to a page linking to the target", %{port: port} do
      assert verify_source("http://blog.test:#{port}/moved") == :valid
    end

    test "gives up after 3 redirects", %{port: port} do
      assert verify_source("http://blog.test:#{port}/hop/3") == :valid
      assert verify_source("http://blog.test:#{port}/hop/0") == :invalid
    end

    test "gives up once the whole check exceeds its deadline, even if each hop is fast enough",
         %{port: port} do
      assert verify_source("http://blog.test:#{port}/sleepy/1") == :invalid
    end

    test "marks the webmention invalid when fetching the source raises" do
      assert verify_source("http://crash.test/post") == :invalid
    end

    test "drops the result of a verification started before the webmention was received again",
         %{port: port} do
      source = "http://blog.test:#{port}/links"
      {:ok, stale} = Receiver.accept(source, @target)
      {:ok, _current} = Receiver.accept(source, @target)

      Receiver.verify(stale)

      assert Repo.get!(ReceivedWebmention, stale.id).status == :pending
    end
  end

  describe "verify_pending/0" do
    test "verifies the webmentions still pending, and only those" do
      port = SourceServer.port(start_supervised!(SourceServer))

      pending =
        Repo.insert!(%ReceivedWebmention{
          source: "http://blog.test:#{port}/links",
          target: @target
        })

      settled =
        Repo.insert!(%ReceivedWebmention{
          source: "http://blog.test:#{port}/nolink",
          target: @target,
          status: :valid
        })

      Receiver.verify_pending()

      assert Repo.get!(ReceivedWebmention, pending.id).status == :valid
      assert Repo.get!(ReceivedWebmention, settled.id).status == :valid
    end
  end
end
