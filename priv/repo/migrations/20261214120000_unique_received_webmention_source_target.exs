defmodule LastCrusader.Repo.Migrations.UniqueReceivedWebmentionSourceTarget do
  use Ecto.Migration

  # Earlier versions stored every resend as a new row: keep the latest one of each (source, target).
  def up do
    execute("""
    DELETE FROM received_webmentions
    WHERE id NOT IN (SELECT MAX(id) FROM received_webmentions GROUP BY source, target)
    """)

    create unique_index(:received_webmentions, [:source, :target])
  end

  def down do
    drop unique_index(:received_webmentions, [:source, :target])
  end
end
