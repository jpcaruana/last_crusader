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
      assert mr_body["remove_source_branch"] == true
    end

    test "does not delete anything on success" do
      mock_mr_flow()

      assert {:ok, :pr_created} = new_file_via_pr()

      refute_received {:step, :delete_branch}
    end

    for {failing_step, skipped_steps, branch_cleaned_up?} <- [
          {:create_branch, [:commit, :open_mr], false},
          {:commit, [:open_mr], true},
          {:open_mr, [], true}
        ] do
      test "fails when #{failing_step} fails" do
        mock_mr_flow(unquote(failing_step))

        assert {:ko, :gitlab_error, _} = new_file_via_pr()

        for step <- unquote(skipped_steps) do
          refute_received {:step, ^step}
        end

        if unquote(branch_cleaned_up?) do
          assert_received {:request, :post, @project_url <> "/repository/branches",
                           %{"branch" => branch}}

          assert_received {:request, :delete, url, _}

          assert url ==
                   @project_url <>
                     "/repository/branches/" <> URI.encode_www_form(branch)
        else
          refute_received {:step, :delete_branch}
        end
      end
    end

    test "reports the original error when the branch cleanup fails too" do
      mock_mr_flow(:commit)
      error_with_cleanup = new_file_via_pr()

      mock_mr_flow([:commit, :delete_branch])

      assert new_file_via_pr() == error_with_cleanup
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

    defp mock_mr_flow(failing_steps \\ []) do
      test_process = self()

      mock(fn env ->
        step = mr_flow_step(env)
        body = if env.body in [nil, ""], do: nil, else: Jason.decode!(env.body)
        send(test_process, {:request, env.method, env.url, body})
        send(test_process, {:step, step})

        if step in List.wrap(failing_steps) do
          {:ok, %Tesla.Env{status: 400, body: %{"message" => "#{step} failed"}}}
        else
          {:ok, mr_flow_response(step)}
        end
      end)
    end

    defp mr_flow_step(%{method: :post, url: @project_url <> "/repository/branches"}),
      do: :create_branch

    defp mr_flow_step(%{method: :post, url: @project_url <> "/repository/files/" <> _}),
      do: :commit

    defp mr_flow_step(%{method: :post, url: @project_url <> "/merge_requests"}), do: :open_mr

    defp mr_flow_response(:delete_branch), do: %Tesla.Env{status: 204, body: ""}
    defp mr_flow_response(_step), do: %Tesla.Env{status: 201, body: %{}}

    defp mr_flow_step(%{method: :delete, url: @project_url <> "/repository/branches/" <> _}),
      do: :delete_branch
  end
end
