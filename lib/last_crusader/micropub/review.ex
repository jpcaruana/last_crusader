defmodule LastCrusader.Micropub.Review do
  @moduledoc """
  Submits a file for review instead of publishing it directly: the file is committed
  on a dedicated branch, and a pull/merge request is opened from it.
  """

  # GitHub and GitLab refuse longer pull/merge request titles
  @max_title_length 255

  @doc """
  Creates `branch`, commits `filename` on it and opens a review titled `title`.

  The title is put on one line and shortened to fit GitHub and GitLab limits.

  If anything fails after the branch was created, the branch is deleted so that a
  failed submission leaves nothing behind. It is kept when the backend could not tell
  whether the review was opened, since deleting the branch would close it.
  """
  @spec submit(module(), String.t(), String.t(), String.t(), String.t()) ::
          {:ok, :submitted_for_review} | {:ko, atom(), any()}
  def submit(backend, filename, content, branch, title) do
    with :ok <- backend.create_branch(branch),
         :ok <-
           commit_and_open_review(
             backend,
             filename,
             content,
             branch,
             shorten(title, @max_title_length)
           ) do
      {:ok, :submitted_for_review}
    end
  end

  @doc """
  Name of the review branch for `filename`, readable by reviewers.

  `filename` must be unique to the submission: the branch name is derived from it.
  """
  @spec branch_name(String.t(), String.t()) :: String.t()
  def branch_name(prefix, filename) do
    readable_part =
      filename
      |> Path.rootname()
      |> String.replace(~r/[^A-Za-z0-9\/_-]/, "-")
      |> String.replace(~r/\/+/, "/")
      |> String.trim("/")

    "#{prefix}/#{readable_part}"
  end

  @doc """
  Puts `text` on one line and cuts it to `max_length` code points, which is what
  GitHub and GitLab count (not graphemes).
  """
  @spec shorten(String.t(), pos_integer()) :: String.t()
  def shorten(text, max_length) do
    code_points = text |> String.replace(~r/\s+/, " ") |> String.codepoints()

    if length(code_points) > max_length,
      do: Enum.join(Enum.take(code_points, max_length - 1)) <> "…",
      else: Enum.join(code_points)
  end

  defp commit_and_open_review(backend, filename, content, branch, title) do
    with {:ok, :content_created} <- backend.new_file(filename, content, branch),
         :ok <- backend.open_review(branch, title) do
      :ok
    else
      {:ko, :unknown_outcome, _} = unknown_outcome ->
        unknown_outcome

      error ->
        backend.delete_branch(branch)
        error
    end
  end
end
