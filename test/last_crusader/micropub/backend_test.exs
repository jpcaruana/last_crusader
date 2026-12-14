defmodule LastCrusader.Micropub.BackendTest do
  use ExUnit.Case, async: true
  alias LastCrusader.Micropub.Backend

  describe "Backend.review_branch/1" do
    test "is derived from the filename" do
      assert "comment/content/notes/a-post/comments/1626350400-" <> suffix =
               Backend.review_branch("content/notes/a-post/comments/1626350400.yml")

      assert suffix =~ ~r/^[0-9a-f]{8}$/
    end

    test "is unique for each submission of the same file" do
      filename = "content/notes/a-post/comments/1626350400.yml"

      assert Backend.review_branch(filename) != Backend.review_branch(filename)
    end

    test "replaces characters that are not allowed in a git ref" do
      assert "comment/content/a-b-c-d--e-" <> _ = Backend.review_branch("content/a b~c:d..e.yml")
    end
  end
end
