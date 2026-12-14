defmodule LastCrusader.Micropub.GitLab do
  @moduledoc """
    Posts content to GitLab
  """
  @behaviour LastCrusader.Micropub.Backend

  require Logger

  @impl LastCrusader.Micropub.Backend
  @spec new_file(String.t(), String.t()) :: {:ko, atom(), any()} | {:ok, :content_created}
  def new_file(filename, filecontent) do
    new_file(
      Application.get_env(:last_crusader, :gitlab_host, "https://gitlab.com"),
      Application.get_env(:last_crusader, :gitlab_token),
      Application.get_env(:last_crusader, :gitlab_project_id),
      filename,
      filecontent,
      Application.get_env(:last_crusader, :gitlab_branch, "main")
    )
  end

  @impl LastCrusader.Micropub.Backend
  @doc """
  shortcut for `new_file/6`, on the given branch

  Uses `Application.get_env/2` for default parameters.
  """
  @spec new_file(String.t(), String.t(), String.t()) ::
          {:ko, atom(), any()} | {:ok, :content_created}
  def new_file(filename, filecontent, branch) do
    new_file(
      Application.get_env(:last_crusader, :gitlab_host, "https://gitlab.com"),
      Application.get_env(:last_crusader, :gitlab_token),
      Application.get_env(:last_crusader, :gitlab_project_id),
      filename,
      filecontent,
      branch
    )
  end

  @doc """
  Creates a commit with the filecontent to GitLab
  """
  @spec new_file(String.t(), String.t(), String.t(), String.t(), String.t(), String.t()) ::
          {:ko, atom(), any()} | {:ok, :content_created}
  def new_file(host, token, project_id, filename, filecontent, branch) do
    body = %{
      "branch" => branch,
      "commit_message" => "new #{filename}\n\nposted with LastCrusader :)",
      "content" => Base.encode64(filecontent),
      "encoding" => "base64"
    }

    encoded_path = URI.encode(filename, &URI.char_unreserved?/1)

    case Tesla.post(
           build_client(host, token),
           "/api/v4/projects/#{project_id}/repository/files/#{encoded_path}",
           body
         ) do
      {:ok, %Tesla.Env{status: status}} when status in [200, 201] ->
        {:ok, :content_created}

      error ->
        Logger.error("GitLab: Error while creating file #{inspect(filename)}:")
        {:ko, :gitlab_error, error}
    end
  end

  @impl LastCrusader.Micropub.Backend
  @doc """
  shortcut for `create_branch/5`

  Uses `Application.get_env/2` for default parameters.
  """
  @spec create_branch(String.t()) :: :ok | {:ko, atom(), any()}
  def create_branch(branch) do
    create_branch(
      Application.get_env(:last_crusader, :gitlab_host, "https://gitlab.com"),
      Application.get_env(:last_crusader, :gitlab_token),
      Application.get_env(:last_crusader, :gitlab_project_id),
      branch,
      Application.get_env(:last_crusader, :gitlab_branch, "main")
    )
  end

  @doc """
  Creates `branch` from `base_branch`
  """
  @spec create_branch(String.t(), String.t(), String.t(), String.t(), String.t()) ::
          :ok | {:ko, atom(), any()}
  def create_branch(host, token, project_id, branch, base_branch) do
    body = %{"branch" => branch, "ref" => base_branch}

    case Tesla.post(
           build_client(host, token),
           "/api/v4/projects/#{project_id}/repository/branches",
           body
         ) do
      {:ok, %Tesla.Env{status: 201}} ->
        :ok

      error ->
        Logger.error("GitLab: Error while creating branch #{inspect(branch)}:")
        {:ko, :gitlab_error, error}
    end
  end

  @impl LastCrusader.Micropub.Backend
  @doc """
  shortcut for `open_review/6`

  Uses `Application.get_env/2` for default parameters.
  """
  @spec open_review(String.t(), String.t()) :: :ok | {:ko, atom(), any()}
  def open_review(branch, title) do
    open_review(
      Application.get_env(:last_crusader, :gitlab_host, "https://gitlab.com"),
      Application.get_env(:last_crusader, :gitlab_token),
      Application.get_env(:last_crusader, :gitlab_project_id),
      branch,
      Application.get_env(:last_crusader, :gitlab_branch, "main"),
      title
    )
  end

  @doc """
  Opens a merge request from `branch` to `base_branch`. The branch is removed once merged.
  """
  @spec open_review(String.t(), String.t(), String.t(), String.t(), String.t(), String.t()) ::
          :ok | {:ko, atom(), any()}
  def open_review(host, token, project_id, branch, base_branch, title) do
    body = %{
      "title" => title,
      "source_branch" => branch,
      "target_branch" => base_branch,
      "remove_source_branch" => true
    }

    case Tesla.post(
           build_client(host, token),
           "/api/v4/projects/#{project_id}/merge_requests",
           body
         ) do
      {:ok, %Tesla.Env{status: 201}} ->
        :ok

      {:ok, %Tesla.Env{status: status} = response} when status >= 500 ->
        Logger.error("GitLab: server error while opening a review for #{inspect(branch)}")
        {:ko, :unreachable, response}

      {:error, reason} ->
        Logger.error("GitLab: no answer while opening a review for #{inspect(branch)}")
        {:ko, :unreachable, reason}

      error ->
        Logger.error("GitLab: Error while opening a merge request for #{inspect(branch)}:")
        {:ko, :gitlab_error, error}
    end
  end

  @impl LastCrusader.Micropub.Backend
  @doc """
  shortcut for `delete_branch/4`

  Uses `Application.get_env/2` for default parameters.
  """
  @spec delete_branch(String.t()) :: :ok | {:ko, atom(), any()}
  def delete_branch(branch) do
    delete_branch(
      Application.get_env(:last_crusader, :gitlab_host, "https://gitlab.com"),
      Application.get_env(:last_crusader, :gitlab_token),
      Application.get_env(:last_crusader, :gitlab_project_id),
      branch
    )
  end

  @doc """
  Deletes `branch`
  """
  @spec delete_branch(String.t(), String.t(), String.t(), String.t()) ::
          :ok | {:ko, atom(), any()}
  def delete_branch(host, token, project_id, branch) do
    encoded_branch = URI.encode_www_form(branch)

    case Tesla.delete(
           build_client(host, token),
           "/api/v4/projects/#{project_id}/repository/branches/#{encoded_branch}"
         ) do
      {:ok, %Tesla.Env{status: 204}} ->
        :ok

      error ->
        Logger.error("GitLab: Error while deleting branch #{inspect(branch)}:")
        {:ko, :gitlab_error, error}
    end
  end

  @impl LastCrusader.Micropub.Backend
  @spec update_file(String.t(), String.t()) :: {:ko, atom(), any()} | {:ok, :content_updated}
  def update_file(filename, filecontent) do
    update_file(
      Application.get_env(:last_crusader, :gitlab_host, "https://gitlab.com"),
      Application.get_env(:last_crusader, :gitlab_token),
      Application.get_env(:last_crusader, :gitlab_project_id),
      filename,
      filecontent,
      Application.get_env(:last_crusader, :gitlab_branch, "main")
    )
  end

  @doc """
  Updates a file on GitLab
  """
  @spec update_file(String.t(), String.t(), String.t(), String.t(), String.t(), String.t()) ::
          {:ko, atom(), any()} | {:ok, :content_updated}
  def update_file(host, token, project_id, filename, filecontent, branch) do
    body = %{
      "branch" => branch,
      "commit_message" => "update #{filename}\n\nposted with LastCrusader :)",
      "content" => Base.encode64(filecontent),
      "encoding" => "base64"
    }

    encoded_path = URI.encode(filename, &URI.char_unreserved?/1)

    case Tesla.put(
           build_client(host, token),
           "/api/v4/projects/#{project_id}/repository/files/#{encoded_path}",
           body
         ) do
      {:ok, %Tesla.Env{status: 200}} ->
        {:ok, :content_updated}

      error ->
        Logger.error("GitLab: Error while updating file #{inspect(filename)}:")
        {:ko, :gitlab_error, error}
    end
  end

  @impl LastCrusader.Micropub.Backend
  @spec get_file(String.t()) :: {:ko, atom(), any()} | {:ok, String.t()}
  def get_file(filename) do
    get_file(
      Application.get_env(:last_crusader, :gitlab_host, "https://gitlab.com"),
      Application.get_env(:last_crusader, :gitlab_token),
      Application.get_env(:last_crusader, :gitlab_project_id),
      filename,
      Application.get_env(:last_crusader, :gitlab_branch, "main")
    )
  end

  @doc """
  Gets file content from GitLab
  """
  @spec get_file(String.t(), String.t(), String.t(), String.t(), String.t()) ::
          {:ko, atom(), any()} | {:ok, String.t()}
  def get_file(host, token, project_id, filename, branch) do
    encoded_path = URI.encode(filename, &URI.char_unreserved?/1)

    case Tesla.get(
           build_client(host, token),
           "/api/v4/projects/#{project_id}/repository/files/#{encoded_path}",
           query: [ref: branch]
         ) do
      {:ok, %Tesla.Env{status: 200, body: body}} ->
        body["content"]
        |> String.replace("\n", "")
        |> Base.decode64()

      error ->
        Logger.error("GitLab: Error while getting file #{inspect(filename)}:")
        {:ko, :gitlab_error, error}
    end
  end

  defp build_client(host, token) do
    {:ok, version} = :application.get_key(:last_crusader, :vsn)

    middleware = [
      {Tesla.Middleware.BaseUrl, host},
      {Tesla.Middleware.JSON, engine: Jason},
      {Tesla.Middleware.Headers,
       [
         {"User-Agent", "Last Crusader/#{version}"},
         {"PRIVATE-TOKEN", token}
       ]}
    ]

    Tesla.client(middleware)
  end
end
