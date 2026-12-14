defmodule LastCrusader.RepoTest do
  use ExUnit.Case, async: true
  alias LastCrusader.Repo

  @moduletag :tmp_dir

  test "init creates the missing parent directory of the database", %{tmp_dir: tmp_dir} do
    database = Path.join([tmp_dir, "missing", "dir", "webmentions.db"])

    assert {:ok, _config} = Repo.init(:supervisor, database: database)
    assert File.dir?(Path.dirname(database))
  end

  test "init leaves an in-memory database config untouched" do
    config = [database: ":memory:", pool_size: 1]

    assert Repo.init(:supervisor, config) == {:ok, config}
  end
end
