defmodule LastCrusader.Micropub.GitHub do
  @moduledoc """
    Posts content to github
  """
  @behaviour LastCrusader.Micropub.Backend

  alias LastCrusader.Micropub.ApiResponse

  @impl LastCrusader.Micropub.Backend
  @doc """
  shortcut for `new_file/6`

  Uses `Application.get_env/2` for default parameters.
  """
  @spec new_file(String.t(), String.t()) :: {:ko, atom(), any()} | {:ok, any()}
  def new_file(filename, filecontent), do: new_file(filename, filecontent, base_branch())

  @impl LastCrusader.Micropub.Backend
  @doc """
  shortcut for `new_file/6`, on the given branch

  Uses `Application.get_env/2` for default parameters.
  """
  @spec new_file(String.t(), String.t(), String.t()) :: {:ko, atom(), any()} | {:ok, any()}
  def new_file(filename, filecontent, branch) do
    new_file(
      Application.get_env(:last_crusader, :github_auth),
      Application.get_env(:last_crusader, :github_user),
      Application.get_env(:last_crusader, :github_repo),
      filename,
      filecontent,
      branch
    )
  end

  @doc """
  Creates a commit with the filecontent to GitHub
  """
  @spec new_file(map(), String.t(), String.t(), String.t(), String.t(), String.t()) ::
          {:ko, atom(), any()} | {:ok, any()}
  def new_file(auth, user, repo, filename, filecontent, branch \\ "master") do
    # ex: auth=%{access_token: "928392873982932"}
    body = %{
      "branch" => branch,
      "message" => "new #{filename}\n\nposted with LastCrusader :)",
      "content" => Base.encode64(filecontent)
    }

    with {:ok, _} <-
           build_client(auth)
           |> commit_new_file(user, repo, filename, body)
           |> ApiResponse.expect([200, 201], "creating file #{inspect(filename)}") do
      {:ok, :content_created}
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
      Application.get_env(:last_crusader, :github_auth),
      Application.get_env(:last_crusader, :github_user),
      Application.get_env(:last_crusader, :github_repo),
      branch,
      base_branch()
    )
  end

  @doc """
  Creates `branch` from the head of `base_branch`
  """
  @spec create_branch(map(), String.t(), String.t(), String.t(), String.t()) ::
          :ok | {:ko, atom(), any()}
  def create_branch(auth, user, repo, branch, base_branch) do
    client = build_client(auth)

    with {:ok, base_sha} <- get_branch_sha(client, user, repo, base_branch),
         {:ok, _} <-
           client
           |> Tesla.post("/repos/#{user}/#{repo}/git/refs", %{
             "ref" => "refs/heads/#{branch}",
             "sha" => base_sha
           })
           |> ApiResponse.expect([201], "creating branch #{inspect(branch)}") do
      :ok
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
      Application.get_env(:last_crusader, :github_auth),
      Application.get_env(:last_crusader, :github_user),
      Application.get_env(:last_crusader, :github_repo),
      branch,
      base_branch(),
      title
    )
  end

  @doc """
  Opens a pull request from `branch` to `base_branch`
  """
  @spec open_review(map(), String.t(), String.t(), String.t(), String.t(), String.t()) ::
          :ok | {:ko, atom(), any()}
  def open_review(auth, user, repo, branch, base_branch, title) do
    body = %{"title" => title, "head" => branch, "base" => base_branch}

    build_client(auth)
    |> Tesla.post("/repos/#{user}/#{repo}/pulls", body)
    |> ApiResponse.expect_review_opened("opening a review for #{inspect(branch)}")
  end

  @impl LastCrusader.Micropub.Backend
  @doc """
  shortcut for `delete_branch/4`

  Uses `Application.get_env/2` for default parameters.
  """
  @spec delete_branch(String.t()) :: :ok | {:ko, atom(), any()}
  def delete_branch(branch) do
    delete_branch(
      Application.get_env(:last_crusader, :github_auth),
      Application.get_env(:last_crusader, :github_user),
      Application.get_env(:last_crusader, :github_repo),
      branch
    )
  end

  @doc """
  Deletes `branch`
  """
  @spec delete_branch(map(), String.t(), String.t(), String.t()) :: :ok | {:ko, atom(), any()}
  def delete_branch(auth, user, repo, branch) do
    with {:ok, _} <-
           build_client(auth)
           |> Tesla.delete("/repos/#{user}/#{repo}/git/refs/heads/#{branch}")
           |> ApiResponse.expect([204], "deleting branch #{inspect(branch)}") do
      :ok
    end
  end

  @impl LastCrusader.Micropub.Backend
  @doc """
  shortcut for `update_file/6`

  Uses `Application.get_env/2` for default parameters.
  """
  @spec update_file(String.t(), String.t()) :: {:ko, atom(), any()} | {:ok, any()}
  def update_file(filename, filecontent) do
    update_file(
      Application.get_env(:last_crusader, :github_auth),
      Application.get_env(:last_crusader, :github_user),
      Application.get_env(:last_crusader, :github_repo),
      filename,
      filecontent,
      base_branch()
    )
  end

  @doc """
  Updates a file on GitHub
  """
  @spec update_file(map(), String.t(), String.t(), String.t(), String.t(), String.t()) ::
          {:ko, atom(), any()} | {:ok, any()}
  def update_file(auth, user, repo, filename, filecontent, branch \\ "master") do
    client = build_client(auth)

    with {:ok, sha} <- get_file_sha(client, user, repo, filename, branch) do
      update_file(client, user, repo, filename, filecontent, sha, branch)
    end
  end

  @impl LastCrusader.Micropub.Backend
  @doc """
  shortcut for `get_file/5`

  Uses `Application.get_env/2` for default parameters.
  """
  @spec get_file(String.t()) :: {:ko, atom(), any()} | {:ok, any()}
  def get_file(filename) do
    get_file(
      Application.get_env(:last_crusader, :github_auth),
      Application.get_env(:last_crusader, :github_user),
      Application.get_env(:last_crusader, :github_repo),
      filename,
      base_branch()
    )
  end

  @doc """
  Gets file content from GitHub
  """
  @spec get_file(map(), String.t(), String.t(), String.t(), String.t()) ::
          {:ko, atom(), any()} | {:ok, any()}
  def get_file(auth, user, repo, filename, branch \\ "master") do
    with {:ok, %Tesla.Env{body: body}} <-
           build_client(auth)
           |> get_file_content(user, repo, filename, branch)
           |> ApiResponse.expect([200], "getting file #{inspect(filename)}") do
      body["content"]
      |> String.replace("\n", "")
      |> Base.decode64()
    end
  end

  # see Github API documentation:
  # https://docs.github.com/en/rest/reference/repos#create-or-update-file-contents
  defp commit_new_file(client, user, repo, filename, body) do
    Tesla.put(client, "/repos/#{user}/#{repo}/contents/#{filename}", body)
  end

  defp get_file_content(client, user, repo, filename, ref) do
    Tesla.get(client, "/repos/#{user}/#{repo}/contents/#{filename}", query: [ref: ref])
  end

  defp update_file(client, user, repo, filename, filecontent, sha, branch) do
    body = %{
      "branch" => branch,
      "message" => "update #{filename}\n\nposted with LastCrusader :)",
      "sha" => sha,
      "content" => Base.encode64(filecontent)
    }

    with {:ok, _} <-
           client
           |> commit_new_file(user, repo, filename, body)
           |> ApiResponse.expect([200], "updating file #{inspect(filename)}") do
      {:ok, :content_updated}
    end
  end

  defp get_file_sha(client, user, repo, filename, ref) do
    with {:ok, %Tesla.Env{body: body}} <-
           client
           |> get_file_content(user, repo, filename, ref)
           |> ApiResponse.expect([200], "getting the sha of #{inspect(filename)}") do
      {:ok, body[:sha] || body["sha"]}
    end
  end

  defp get_branch_sha(client, user, repo, branch) do
    with {:ok, %Tesla.Env{body: body}} <-
           client
           |> Tesla.get("/repos/#{user}/#{repo}/git/refs/heads/#{branch}")
           |> ApiResponse.expect([200], "getting the head of #{inspect(branch)}") do
      {:ok, body["object"]["sha"]}
    end
  end

  defp base_branch, do: Application.get_env(:last_crusader, :github_branch, "master")

  defp build_client(auth) do
    {:ok, version} = :application.get_key(:last_crusader, :vsn)

    middleware = [
      {Tesla.Middleware.BaseUrl, "https://api.github.com"},
      {Tesla.Middleware.JSON, engine: Jason},
      Tesla.Middleware.FormUrlencoded,
      {Tesla.Middleware.Headers,
       [
         {"User-Agent", "Last Crusader/#{version}"},
         {"Authorization", "Bearer #{auth.access_token}"}
       ]}
    ]

    Tesla.client(middleware)
  end
end
