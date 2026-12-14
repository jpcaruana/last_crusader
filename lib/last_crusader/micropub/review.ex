defmodule LastCrusader.Micropub.Review do
  @moduledoc """
  Submits a file for review instead of publishing it directly: the file is committed
  on a dedicated branch, and a pull/merge request is opened from it.
  """

  @doc """
  Creates `branch`, commits `filename` on it and opens a review titled `title`.

  If anything fails after the branch was created, the branch is deleted so that a
  failed submission leaves nothing behind. It is kept when the backend could not tell
  whether the review was opened, since deleting the branch would close it.
  """
  @spec submit(module(), String.t(), String.t(), String.t(), String.t()) ::
          {:ok, :submitted_for_review} | {:ko, atom(), any()}
  def submit(backend, filename, content, branch, title) do
    with :ok <- backend.create_branch(branch),
         :ok <- commit_and_open_review(backend, filename, content, branch, title) do
      {:ok, :submitted_for_review}
    end
  end

  @doc """
  Name of a review branch.

  Derived from the filename so reviewers can tell what it is about, with a random
  suffix so that concurrent submissions never collide.
  """
  @spec branch_name(String.t(), String.t()) :: String.t()
  def branch_name(prefix, filename) do
    readable_part =
      filename
      |> Path.rootname()
      |> String.replace(~r/[^A-Za-z0-9\/_-]/, "-")
      |> String.replace(~r/\/+/, "/")
      |> String.trim("/")

    suffix = :crypto.strong_rand_bytes(4) |> Base.encode16(case: :lower)

    "#{prefix}/#{readable_part}-#{suffix}"
  end

  defp commit_and_open_review(backend, filename, content, branch, title) do
    with {:ok, :content_created} <- backend.new_file(filename, content, branch),
         :ok <- backend.open_review(branch, title) do
      :ok
    else
      {:ko, :unreachable, _} = unknown_outcome ->
        unknown_outcome

      error ->
        backend.delete_branch(branch)
        error
    end
  end
end
