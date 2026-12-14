defmodule LastCrusader.Micropub.Backend do
  @moduledoc """
  Behaviour for git backends used to persist Hugo post files.

  Branches are created from, and reviews target, the backend's configured branch.
  """
  @callback new_file(filename :: String.t(), content :: String.t()) ::
              {:ok, :content_created} | {:ko, atom(), any()}

  @callback new_file(filename :: String.t(), content :: String.t(), branch :: String.t()) ::
              {:ok, :content_created} | {:ko, atom(), any()}

  @callback update_file(filename :: String.t(), content :: String.t()) ::
              {:ok, :content_updated} | {:ko, atom(), any()}

  @callback get_file(filename :: String.t()) ::
              {:ok, String.t()} | {:ko, atom(), any()}

  @callback create_branch(branch :: String.t()) :: :ok | {:ko, atom(), any()}

  @doc """
  Opens a pull/merge request from `branch`.

  Returns `{:ko, :unknown_outcome, reason}` when no answer or a server error came back:
  the request may have been opened anyway.
  """
  @callback open_review(branch :: String.t(), title :: String.t()) :: :ok | {:ko, atom(), any()}

  @callback delete_branch(branch :: String.t()) :: :ok | {:ko, atom(), any()}
end
