defmodule LastCrusader.Micropub.ReviewTest do
  use ExUnit.Case, async: true
  alias LastCrusader.Micropub.Review

  defmodule FakeBackend do
    @moduledoc false
    @behaviour LastCrusader.Micropub.Backend

    @impl true
    def create_branch(branch), do: step(:create_branch, [branch])

    @impl true
    def new_file(filename, content, branch),
      do: step(:new_file, [filename, content, branch], {:ok, :content_created})

    @impl true
    def open_review(branch, title), do: step(:open_review, [branch, title])

    @impl true
    def delete_branch(branch), do: step(:delete_branch, [branch])

    @impl true
    def new_file(_filename, _content), do: raise("not used")

    @impl true
    def update_file(_filename, _content), do: raise("not used")

    @impl true
    def get_file(_filename), do: raise("not used")

    defp step(name, args, success \\ :ok) do
      send(self(), {:called, name, args})

      cond do
        name in Process.get(:failing_steps, []) -> {:ko, :fake_error, name}
        name in Process.get(:unreachable_steps, []) -> {:ko, :unreachable, :timeout}
        true -> success
      end
    end
  end

  defp submit(failing_steps \\ []) do
    Process.put(:failing_steps, failing_steps)
    Review.submit(FakeBackend, "a/file.yml", "content", "review/branch", "Some title")
  end

  describe "Review.submit/5" do
    test "creates the branch, commits the file on it and opens a review" do
      assert submit() == {:ok, :submitted_for_review}

      assert_received {:called, :create_branch, ["review/branch"]}
      assert_received {:called, :new_file, ["a/file.yml", "content", "review/branch"]}
      assert_received {:called, :open_review, ["review/branch", "Some title"]}
      refute_received {:called, :delete_branch, _}
    end

    test "stops when the branch cannot be created" do
      assert submit([:create_branch]) == {:ko, :fake_error, :create_branch}

      refute_received {:called, :new_file, _}
      refute_received {:called, :delete_branch, _}
    end

    test "deletes the branch when the file cannot be committed" do
      assert submit([:new_file]) == {:ko, :fake_error, :new_file}

      refute_received {:called, :open_review, _}
      assert_received {:called, :delete_branch, ["review/branch"]}
    end

    test "deletes the branch when the review cannot be opened" do
      assert submit([:open_review]) == {:ko, :fake_error, :open_review}

      assert_received {:called, :delete_branch, ["review/branch"]}
    end

    test "keeps the branch when the review may have been opened" do
      Process.put(:unreachable_steps, [:open_review])

      assert submit() == {:ko, :unreachable, :timeout}

      refute_received {:called, :delete_branch, _}
    end

    test "reports the original error when the branch cleanup fails too" do
      assert submit([:new_file, :delete_branch]) == {:ko, :fake_error, :new_file}
    end
  end

  describe "Review.branch_name/2" do
    test "is derived from the prefix and the filename" do
      assert "comment/content/notes/a-post/comments/1626350400-" <> suffix =
               Review.branch_name("comment", "content/notes/a-post/comments/1626350400.yml")

      assert suffix =~ ~r/^[0-9a-f]{8}$/
    end

    test "is unique for each submission of the same file" do
      filename = "content/notes/a-post/comments/1626350400.yml"

      assert Review.branch_name("comment", filename) != Review.branch_name("comment", filename)
    end

    test "replaces characters that are not allowed in a git ref" do
      assert "comment/content/a-b-c-d--e-" <> _ =
               Review.branch_name("comment", "content/a b~c:d..e.yml")
    end

    test "has no empty path segment" do
      assert "comment/content/notes/a-post/comments/1-" <> _ =
               Review.branch_name("comment", "/content//notes/a-post//comments/1.yml")
    end
  end
end
