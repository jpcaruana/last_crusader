defmodule LastCrusader.Repo.Migrations.AddAttemptToReceivedWebmentions do
  use Ecto.Migration

  def change do
    alter table(:received_webmentions) do
      add :attempt, :integer, null: false, default: 1
    end
  end
end
