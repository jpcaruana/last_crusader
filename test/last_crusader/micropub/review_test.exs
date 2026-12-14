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
      Map.get(Process.get(:step_failures), name, success)
    end
  end

  defp submit(step_failures \\ %{}, title \\ "Some title") do
    Process.put(:step_failures, step_failures)
    Review.submit(FakeBackend, "a/file.yml", "content", "review/branch", title)
  end

  defp failure(step), do: {:ko, :fake_error, step}

  describe "Review.submit/5" do
    test "creates the branch, commits the file on it and opens a review" do
      assert submit() == {:ok, :submitted_for_review}

      assert_received {:called, :create_branch, ["review/branch"]}
      assert_received {:called, :new_file, ["a/file.yml", "content", "review/branch"]}
      assert_received {:called, :open_review, ["review/branch", "Some title"]}
      refute_received {:called, :delete_branch, _}
    end

    test "stops when the branch cannot be created" do
      assert submit(%{create_branch: failure(:create_branch)}) == failure(:create_branch)

      refute_received {:called, :new_file, _}
      refute_received {:called, :delete_branch, _}
    end

    test "deletes the branch when the file cannot be committed" do
      assert submit(%{new_file: failure(:new_file)}) == failure(:new_file)

      refute_received {:called, :open_review, _}
      assert_received {:called, :delete_branch, ["review/branch"]}
    end

    test "deletes the branch when the review cannot be opened" do
      assert submit(%{open_review: failure(:open_review)}) == failure(:open_review)

      assert_received {:called, :delete_branch, ["review/branch"]}
    end

    test "keeps the branch when the review may have been opened" do
      unknown_outcome = {:ko, :unknown_outcome, :timeout}

      assert submit(%{open_review: unknown_outcome}) == unknown_outcome

      refute_received {:called, :delete_branch, _}
    end

    test "reports the original error when the branch cleanup fails too" do
      assert submit(%{new_file: failure(:new_file), delete_branch: failure(:delete_branch)}) ==
               failure(:new_file)
    end

    test "opens the review with a single-line title within the API limit" do
      long_title = "First line\nsecond line " <> String.duplicate("é", 200)

      assert {:ok, :submitted_for_review} = submit(%{}, long_title)

      assert_received {:called, :open_review, [_branch, title]}
      assert String.starts_with?(title, "First line second line e")
      assert length(String.codepoints(title)) == 255
      assert String.ends_with?(title, "…")
    end
  end

  describe "Review.shorten/2" do
    test "keeps a short text as is" do
      assert Review.shorten("Author", 80) == "Author"
    end

    test "puts the text on one line" do
      assert Review.shorten("Line one\n\n  Line two", 80) == "Line one Line two"
    end

    test "cuts the text at the given number of code points" do
      assert Review.shorten("abcdef", 4) == "abc…"
    end
  end

  describe "Review.branch_name/2" do
    test "is derived from the prefix and the filename" do
      assert Review.branch_name("comment", "content/notes/a-post/comments/1626350400-ab12.yml") ==
               "comment/content/notes/a-post/comments/1626350400-ab12"
    end

    test "replaces characters that are not allowed in a git ref" do
      assert Review.branch_name("comment", "content/a b~c:d..e.yml") ==
               "comment/content/a-b-c-d--e"
    end

    test "has no empty path segment" do
      assert Review.branch_name("comment", "/content//notes/a-post//comments/1.yml") ==
               "comment/content/notes/a-post/comments/1"
    end
  end
end
