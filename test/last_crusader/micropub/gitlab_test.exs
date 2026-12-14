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

  describe "GitLab.new_file_via_pr/6" do
    test "creates a branch from the base branch, commits the file on it and opens a MR" do
      mock_mr_flow()

      assert new_file_via_pr() == {:ok, :pr_created}

      assert_received {:request, :post, @project_url <> "/repository/branches",
                       create_branch_body}

      assert %{"branch" => branch, "ref" => "main"} = create_branch_body
      assert branch =~ ~r/^comment\/test-[0-9a-f]{8}$/

      assert_received {:request, :post, @project_url <> "/repository/files/test.txt", commit_body}

      assert commit_body["branch"] == branch
      assert Base.decode64!(commit_body["content"]) == "this is a text file"

      assert_received {:request, :post, @project_url <> "/merge_requests", mr_body}
      assert %{"source_branch" => ^branch, "target_branch" => "main"} = mr_body
    end

    for {failing_step, skipped_steps} <- [
          create_branch: [:commit, :open_mr],
          commit: [:open_mr],
          open_mr: []
        ] do
      test "fails when #{failing_step} fails" do
        mock_mr_flow(unquote(failing_step))

        assert {:ko, :gitlab_error, _} = new_file_via_pr()

        for step <- unquote(skipped_steps) do
          refute_received {:step, ^step}
        end
      end
    end

    defp new_file_via_pr do
      GitLab.new_file_via_pr(
        "https://gitlab.com",
        "glpat-secret",
        "namespace%2Frepo",
        "test.txt",
        "this is a text file",
        "main"
      )
    end

    defp mock_mr_flow(failing_step \\ nil) do
      test_process = self()

      mock(fn env ->
        step = mr_flow_step(env)
        send(test_process, {:request, env.method, env.url, Jason.decode!(env.body)})
        send(test_process, {:step, step})

        if step == failing_step do
          {:ok, %Tesla.Env{status: 400, body: %{"message" => "#{step} failed"}}}
        else
          {:ok, %Tesla.Env{status: 201, body: %{}}}
        end
      end)
    end

    defp mr_flow_step(%{method: :post, url: @project_url <> "/repository/branches"}),
      do: :create_branch

    defp mr_flow_step(%{method: :post, url: @project_url <> "/repository/files/" <> _}),
      do: :commit

    defp mr_flow_step(%{method: :post, url: @project_url <> "/merge_requests"}), do: :open_mr
  end
end
