defmodule LastCrusader.Repo.Migrations.UniqueReceivedWebmentionSourceTarget do
  use Ecto.Migration

  def change do
    create unique_index(:received_webmentions, [:source, :target])
  end
end
