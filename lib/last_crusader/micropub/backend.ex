defmodule LastCrusader.Micropub.Backend do
  @moduledoc """
  Behaviour for git backends used to persist Hugo post files.
  """
  @callback new_file(filename :: String.t(), content :: String.t()) ::
              {:ok, :content_created} | {:ko, atom(), any()}

  @callback new_file_via_pr(filename :: String.t(), content :: String.t()) ::
              {:ok, :submitted_for_review} | {:ko, atom(), any()}

  @callback update_file(filename :: String.t(), content :: String.t()) ::
              {:ok, :content_updated} | {:ko, atom(), any()}

  @callback get_file(filename :: String.t()) ::
              {:ok, String.t()} | {:ko, atom(), any()}

  @doc """
  Name of the branch holding a file submitted for review.

  Derived from the filename so reviewers can tell what it is about, with a random
  suffix so that concurrent submissions never collide.
  """
  @spec review_branch(String.t()) :: String.t()
  def review_branch(filename) do
    readable_part =
      filename
      |> Path.rootname()
      |> String.replace(~r/[^A-Za-z0-9\/_-]/, "-")

    suffix = :crypto.strong_rand_bytes(4) |> Base.encode16(case: :lower)

    "comment/#{readable_part}-#{suffix}"
  end
end
