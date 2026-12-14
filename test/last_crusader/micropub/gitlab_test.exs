defmodule LastCrusader.Micropub.GitLabTest do
  use ExUnit.Case, async: true
  import Tesla.Mock
  alias LastCrusader.Micropub.GitLab

  @project_url "https://gitlab.com/api/v4/projects/namespace%2Frepo"

  describe "GitLab.new_file/6" do
    test "file creation success" do
      mock(fn %{method: :post} ->
        {:ok, %Tesla.Env{status: 201, body: %{"file_path" => "test.txt", "branch" => "main"}}}
      end)

      assert GitLab.new_file(
               "https://gitlab.com",
               "glpat-secret",
               "namespace%2Frepo",
               "test.txt",
               "this is a text file",
               "main"
             ) == {:ok, :content_created}
    end

    test "file creation error" do
      mock(fn %{method: :post} ->
        {:ok, %Tesla.Env{status: 401, body: %{"message" => "401 Unauthorized"}}}
      end)

      assert {:ko, :gitlab_error, _} =
               GitLab.new_file(
                 "https://gitlab.com",
                 "bad-token",
                 "namespace%2Frepo",
                 "test.txt",
                 "this is a text file",
                 "main"
               )
    end
  end

  describe "GitLab.update_file/6" do
    test "file update success" do
      mock(fn %{method: :put} ->
        {:ok, %Tesla.Env{status: 200, body: %{"file_path" => "test.txt", "branch" => "main"}}}
      end)

      assert GitLab.update_file(
               "https://gitlab.com",
               "glpat-secret",
               "namespace%2Frepo",
               "test.txt",
               "this is updated content",
               "main"
             ) == {:ok, :content_updated}
    end

    test "file update error" do
      mock(fn %{method: :put} ->
        {:ok, %Tesla.Env{status: 404, body: %{"message" => "404 File Not Found"}}}
      end)

      assert {:ko, :gitlab_error, _} =
               GitLab.update_file(
                 "https://gitlab.com",
                 "glpat-secret",
                 "namespace%2Frepo",
                 "test.txt",
                 "this is updated content",
                 "main"
               )
    end
  end

  describe "GitLab.get_file/5" do
    test "get file success" do
      content = "some content in the file"

      mock(fn %{method: :get} ->
        {:ok,
         %Tesla.Env{
           status: 200,
           body: %{
             "file_name" => "test.txt",
             "content" => Base.encode64(content),
             "encoding" => "base64"
           }
         }}
      end)

      assert {:ok, ^content} =
               GitLab.get_file(
                 "https://gitlab.com",
                 "glpat-secret",
                 "namespace%2Frepo",
                 "test.txt",
                 "main"
               )
    end

    test "get file error" do
      mock(fn %{method: :get} ->
        {:ok, %Tesla.Env{status: 404, body: %{"message" => "404 File Not Found"}}}
      end)

      assert {:ko, :gitlab_error, _} =
               GitLab.get_file(
                 "https://gitlab.com",
                 "glpat-secret",
                 "namespace%2Frepo",
                 "test.txt",
                 "main"
               )
    end
  end

  describe "GitLab.create_branch/5" do
    test "creates the branch from the base branch" do
      mock_recording(fn %{method: :post} -> {:ok, %Tesla.Env{status: 201, body: %{}}} end)

      assert create_branch() == :ok

      assert_received {:request, :post, @project_url <> "/repository/branches",
                       %{"branch" => "review/branch", "ref" => "main"}}
    end

    test "fails when the branch cannot be created" do
      mock_recording(fn %{method: :post} -> {:ok, %Tesla.Env{status: 400, body: %{}}} end)

      assert {:ko, :gitlab_error, _} = create_branch()
    end
  end

  describe "GitLab.open_review/6" do
    test "opens a merge request that removes the branch once merged" do
      mock_recording(fn %{method: :post} -> {:ok, %Tesla.Env{status: 201, body: %{}}} end)

      assert open_review() == :ok

      assert_received {:request, :post, @project_url <> "/merge_requests",
                       %{
                         "source_branch" => "review/branch",
                         "target_branch" => "main",
                         "title" => "A title",
                         "remove_source_branch" => true
                       }}
    end

    test "tells when GitLab answered with a server error" do
      mock_recording(fn %{method: :post} -> {:ok, %Tesla.Env{status: 502, body: ""}} end)

      assert {:ko, :unreachable, %Tesla.Env{status: 502}} = open_review()
    end

    test "tells when GitLab could not be reached" do
      mock_recording(fn %{method: :post} -> {:error, :timeout} end)

      assert open_review() == {:ko, :unreachable, :timeout}
    end

    test "fails when the merge request cannot be opened" do
      mock_recording(fn %{method: :post} -> {:ok, %Tesla.Env{status: 409, body: %{}}} end)

      assert {:ko, :gitlab_error, _} = open_review()
    end
  end

  describe "GitLab.delete_branch/4" do
    test "deletes the branch" do
      mock_recording(fn %{method: :delete} -> {:ok, %Tesla.Env{status: 204, body: ""}} end)

      assert delete_branch() == :ok

      assert_received {:request, :delete, @project_url <> "/repository/branches/review%2Fbranch",
                       _}
    end

    test "fails when the branch cannot be deleted" do
      mock_recording(fn %{method: :delete} -> {:ok, %Tesla.Env{status: 404, body: %{}}} end)

      assert {:ko, :gitlab_error, _} = delete_branch()
    end
  end

  @host "https://gitlab.com"
  @token "glpat-secret"
  @project "namespace%2Frepo"

  defp create_branch, do: GitLab.create_branch(@host, @token, @project, "review/branch", "main")

  defp open_review,
    do: GitLab.open_review(@host, @token, @project, "review/branch", "main", "A title")

  defp delete_branch, do: GitLab.delete_branch(@host, @token, @project, "review/branch")

  defp mock_recording(respond) do
    test_process = self()

    mock(fn env ->
      body = if env.body in [nil, ""], do: nil, else: Jason.decode!(env.body)
      send(test_process, {:request, env.method, env.url, body})
      respond.(env)
    end)
  end
end
