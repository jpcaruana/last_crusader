defmodule LastCrusader.RepoMigrationsTest do
  use ExUnit.Case, async: false
  alias LastCrusader.Repo
  alias LastCrusader.Webmentions.ReceivedWebmention

  @unique_index_version 20_261_214_120_000

  setup do
    Repo.delete_all(ReceivedWebmention)
    on_exit(fn -> Ecto.Migrator.run(Repo, :up, all: true, log: false) end)
  end

  test "the unique (source, target) index keeps only the latest of duplicated webmentions" do
    Ecto.Migrator.run(Repo, :down, to: @unique_index_version, log: false)

    row = fn status ->
      %{
        source: "https://example.com/post",
        target: "https://some.url.fr/note/1",
        status: status,
        inserted_at: ~N[2026-01-01 00:00:00]
      }
    end

    Repo.insert_all("received_webmentions", [row.("invalid"), row.("valid")])

    Ecto.Migrator.run(Repo, :up, all: true, log: false)

    assert [%ReceivedWebmention{status: "valid"}] = Repo.all(ReceivedWebmention)
  end
end
