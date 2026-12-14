defmodule LastCrusader.Repo do
  @moduledoc false
  use Ecto.Repo,
    otp_app: :last_crusader,
    adapter: Ecto.Adapters.SQLite3

  @doc "Creates the database's parent directory: SQLite creates the file, but not its directory."
  @impl true
  def init(_context, config) do
    case config[:database] do
      ":memory:" -> :ok
      database -> database |> Path.dirname() |> File.mkdir_p!()
    end

    {:ok, config}
  end
end
