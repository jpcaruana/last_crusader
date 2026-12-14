defmodule LastCrusader.Webmentions.ReceiverTest do
  use ExUnit.Case, async: false
  import Tesla.Mock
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
      assert record.status == "pending"
    end

    test "accepting the same source and target again resets the existing record to pending" do
      {:ok, %ReceivedWebmention{id: id}} = Receiver.accept(@source, @target)

      ReceivedWebmention
      |> Repo.get!(id)
      |> Ecto.Changeset.change(status: "valid")
      |> Repo.update!()

      assert {:ok, %ReceivedWebmention{id: ^id}} = Receiver.accept(@source, @target)
      assert Repo.aggregate(ReceivedWebmention, :count) == 1
      assert Repo.get!(ReceivedWebmention, id).status == "pending"
    end
  end

  describe "verify/1 (synchronous status update)" do
    test "updates status to valid when source links to target" do
      {:ok, webmention} = Receiver.accept(@source, @target)

      mock(fn %{method: :get, url: @source} ->
        {:ok, %Tesla.Env{status: 200, body: ~s(<a href="#{@target}">link</a>)}}
      end)

      Receiver.verify(webmention)

      record = Repo.get!(ReceivedWebmention, webmention.id)
      assert record.status == "valid"
    end

    test "updates status to invalid when source does not link to target" do
      {:ok, webmention} = Receiver.accept(@source, @target)

      mock(fn %{method: :get, url: @source} ->
        {:ok, %Tesla.Env{status: 200, body: "<p>No links here</p>"}}
      end)

      Receiver.verify(webmention)

      record = Repo.get!(ReceivedWebmention, webmention.id)
      assert record.status == "invalid"
    end

    test "does not follow a redirect to an internal address" do
      {:ok, webmention} = Receiver.accept(@source, @target)
      internal = "http://169.254.169.254/latest/meta-data/"

      mock(fn
        %{method: :get, url: @source} ->
          {:ok, %Tesla.Env{status: 302, headers: [{"location", internal}]}}

        %{method: :get, url: ^internal} ->
          send(self(), :internal_fetched)
          {:ok, %Tesla.Env{status: 200, body: ~s(<a href="#{@target}">link</a>)}}
      end)

      Receiver.verify(webmention)

      refute_received :internal_fetched
      assert Repo.get!(ReceivedWebmention, webmention.id).status == "invalid"
    end

    test "does not fetch a source whose host resolves to an internal address" do
      source = "https://blog.internal.example/post"
      {:ok, webmention} = Receiver.accept(source, @target)

      mock(fn %{method: :get, url: ^source} ->
        send(self(), :internal_fetched)
        {:ok, %Tesla.Env{status: 200, body: ~s(<a href="#{@target}">link</a>)}}
      end)

      Receiver.verify(webmention)

      refute_received :internal_fetched
      assert Repo.get!(ReceivedWebmention, webmention.id).status == "invalid"
    end

    test "follows a relative redirect to a page linking to the target" do
      {:ok, webmention} = Receiver.accept(@source, @target)
      moved = "https://example.com/moved"

      mock(fn
        %{method: :get, url: @source} ->
          {:ok, %Tesla.Env{status: 301, headers: [{"location", "/moved"}]}}

        %{method: :get, url: ^moved} ->
          {:ok, %Tesla.Env{status: 200, body: ~s(<a href="#{@target}">link</a>)}}
      end)

      Receiver.verify(webmention)

      assert Repo.get!(ReceivedWebmention, webmention.id).status == "valid"
    end

    test "gives up after 3 redirects" do
      {:ok, webmention} = Receiver.accept(@source, @target)

      mock(fn
        %{method: :get, url: "https://example.com/hop/4"} ->
          {:ok, %Tesla.Env{status: 200, body: ~s(<a href="#{@target}">link</a>)}}

        %{method: :get, url: url} ->
          next =
            case url do
              @source -> 1
              "https://example.com/hop/" <> n -> String.to_integer(n) + 1
            end

          {:ok, %Tesla.Env{status: 302, headers: [{"location", "/hop/#{next}"}]}}
      end)

      Receiver.verify(webmention)

      assert Repo.get!(ReceivedWebmention, webmention.id).status == "invalid"
    end

    test "a stale verification does not overwrite the result of a newer one" do
      {:ok, stale} = Receiver.accept(@source, @target)
      {:ok, current} = Receiver.accept(@source, @target)

      mock(fn %{method: :get, url: @source} ->
        {:ok, %Tesla.Env{status: 200, body: "<p>Link removed</p>"}}
      end)

      Receiver.verify(current)

      mock(fn %{method: :get, url: @source} ->
        {:ok, %Tesla.Env{status: 200, body: ~s(<a href="#{@target}">link</a>)}}
      end)

      Receiver.verify(stale)

      assert Repo.get!(ReceivedWebmention, current.id).status == "invalid"
    end
  end
end
