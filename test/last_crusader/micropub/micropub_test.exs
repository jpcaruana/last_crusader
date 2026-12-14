defmodule LastCrusader.Micropub.MicropubTest do
  use ExUnit.Case, async: false
  import Tesla.Mock
  alias LastCrusader.Micropub
  alias LastCrusader.Cache.MemoryTokenStore

  @me "https://some.url.fr/"

  defp cache_token(token, scope) do
    MemoryTokenStore.cache({:access_token, token}, %{
      me: @me,
      scope: scope,
      client_id: "https://webapp.example.org/"
    })
  end

  describe "Micropub.add_keyword_to_post/2" do
    test "success" do
      LastCrusader.Micropub.MockGithub.mock_ok_update_doc()

      published_page_url = "https://some.url.fr/notes/2021/08/06/test.hthml"

      {:ok, ^published_page_url} =
        Micropub.add_keyword_to_post(published_page_url, {"newkey", "value"})
    end
  end

  describe "Micropub.comment/2" do
    test "success" do
      LastCrusader.Micropub.MockGithub.mock_ok_create_pr()

      params = %{
        "author" => "Author of the Comment",
        "original_page" => "https://some.url.fr/notes/2021/07/15/a-post/",
        "comment" => "This is the comment: Great content!",
        "link" => "https://some-user-page.com/"
      }

      expected_text = """
      date: 2015-01-24T00:50:07+01:00
      author: "Author of the Comment"
      link: "https://some-user-page.com/"
      comment: "This is the comment: Great content!"
      """

      assert {{:ok, :submitted_for_review}, expected_text} == Micropub.comment(params, now())

      assert_received {:request, :post,
                       "https://api.github.com/repos/some_uer/some_repo/git/refs",
                       %{"ref" => "refs/heads/comment/" <> _}}

      assert_received {:request, :post, "https://api.github.com/repos/some_uer/some_repo/pulls",
                       %{
                         "title" =>
                           "Comment by Author of the Comment on https://some.url.fr/notes/2021/07/15/a-post/",
                         "head" => "comment/" <> _
                       }}
    end

    test "two comments on the same page in the same second go to different files" do
      LastCrusader.Micropub.MockGithub.mock_ok_create_pr()

      params = %{
        "author" => "Author of the Comment",
        "original_page" => "https://some.url.fr/notes/2021/07/15/a-post/",
        "comment" => "Great content!"
      }

      assert {{:ok, :submitted_for_review}, _} = Micropub.comment(params, now())
      assert {{:ok, :submitted_for_review}, _} = Micropub.comment(params, now())

      assert_received {:request, :put, first_url, _}
      assert_received {:request, :put, second_url, _}

      timestamp = Integer.to_string(DateTime.to_unix(now(), :second))
      assert first_url =~ ~r/\/comments\/#{timestamp}-[0-9a-f]{8}\.yml$/
      assert second_url =~ ~r/\/comments\/#{timestamp}-[0-9a-f]{8}\.yml$/
      assert first_url != second_url
    end

    test "the review title fits in one line whatever the author" do
      LastCrusader.Micropub.MockGithub.mock_ok_create_pr()
      page = "https://some.url.fr/notes/2021/07/15/a-post/"

      params = %{
        "author" => "Line one\nLine two" <> String.duplicate("a", 300),
        "original_page" => page,
        "comment" => "Great content!"
      }

      assert {{:ok, :submitted_for_review}, _} = Micropub.comment(params, now())

      assert_received {:request, :post, "https://api.github.com/repos/some_uer/some_repo/pulls",
                       %{"title" => title}}

      expected_author = String.slice("Line one Line two" <> String.duplicate("a", 300), 0, 79)
      assert title == "Comment by #{expected_author}… on #{page}"
    end

    test "the review title stays within the API limit whatever the page" do
      LastCrusader.Micropub.MockGithub.mock_ok_create_pr()
      page = "https://some.url.fr/notes/" <> String.duplicate("a", 300) <> "/"

      params = %{"author" => "Author", "original_page" => page, "comment" => "Great content!"}

      assert {{:ok, :submitted_for_review}, _} = Micropub.comment(params, now())

      assert_received {:request, :post, "https://api.github.com/repos/some_uer/some_repo/pulls",
                       %{"title" => title}}

      assert String.length(title) == 255
      assert String.starts_with?(title, "Comment by Author on https://some.url.fr/notes/aaa")
      assert String.ends_with?(title, "a…")
    end

    for field <- ["author", "comment", "original_page", "link"] do
      test "#{field} must be a string" do
        LastCrusader.Micropub.MockGithub.mock_ok_create_pr()

        params =
          Map.put(
            %{
              "author" => "Author",
              "original_page" => "https://some.url.fr/notes/2021/07/15/a-post/",
              "comment" => "Great content!"
            },
            unquote(field),
            ["not", "a", "string"]
          )

        assert {:error, :invalid_parameter} == Micropub.comment(params, now())
      end
    end

    test "user input cannot inject YAML" do
      LastCrusader.Micropub.MockGithub.mock_ok_create_pr()

      params = %{
        "author" => "Mallory\nlink: javascript:alert(1)",
        "original_page" => "https://some.url.fr/notes/2021/07/15/a-post/",
        "comment" => "First line\nauthor: \"someone else\"\n\\ end",
        "link" => "https://mallory.example/\ncomment: replaced"
      }

      expected_text = """
      date: 2015-01-24T00:50:07+01:00
      author: "Mallory\\nlink: javascript:alert(1)"
      link: "https://mallory.example/\\ncomment: replaced"
      comment: "First line\\nauthor: \\"someone else\\"\\n\\\\ end"
      """

      assert {{:ok, :submitted_for_review}, expected_text} == Micropub.comment(params, now())
    end

    test "unicode line separators are escaped too" do
      LastCrusader.Micropub.MockGithub.mock_ok_create_pr()

      params = %{
        "author" => "Author",
        "original_page" => "https://some.url.fr/notes/2021/07/15/a-post/",
        "comment" => "before\u2028after\u2029end"
      }

      assert {{:ok, :submitted_for_review}, text} = Micropub.comment(params, now())
      assert text =~ ~S(comment: "before\u2028after\u2029end")
    end

    test "the review title limit counts code points, not graphemes" do
      LastCrusader.Micropub.MockGithub.mock_ok_create_pr()
      letter_with_combining_marks = "e" <> String.duplicate("\u0301", 10)

      params = %{
        "author" => String.duplicate(letter_with_combining_marks, 80),
        "original_page" => "https://some.url.fr/notes/2021/07/15/a-post/",
        "comment" => "Great content!"
      }

      assert {{:ok, :submitted_for_review}, _} = Micropub.comment(params, now())

      assert_received {:request, :post, "https://api.github.com/repos/some_uer/some_repo/pulls",
                       %{"title" => title}}

      assert length(String.codepoints(title)) <= 255
    end

    test "success (link is not mandatory)" do
      LastCrusader.Micropub.MockGithub.mock_ok_create_pr()

      params = %{
        "author" => "Author of the Comment",
        "original_page" => "https://some.url.fr/notes/2021/07/15/a-post/",
        "comment" => "This is the comment: Great content!"
      }

      expected_text = """
      date: 2015-01-24T00:50:07+01:00
      author: "Author of the Comment"
      comment: "This is the comment: Great content!"
      """

      assert {{:ok, :submitted_for_review}, expected_text} == Micropub.comment(params, now())
    end

    test "original_page is mandatory" do
      LastCrusader.Micropub.MockGithub.mock_ok_create_pr()

      params = %{
        "author" => "Author of the Comment",
        "comment" => "This is the comment: Great content!",
        "link" => "https://some-user-page.com/"
      }

      assert {:error, :missing_parameter} == Micropub.comment(params, now())
    end

    test "author is mandatory" do
      LastCrusader.Micropub.MockGithub.mock_ok_create_pr()

      params = %{
        "original_page" => "https://some.url.fr/notes/2021/07/15/a-post/",
        "comment" => "This is the comment: Great content!",
        "link" => "https://some-user-page.com/"
      }

      assert {:error, :missing_parameter} == Micropub.comment(params, now())
    end

    test "comment is mandatory" do
      LastCrusader.Micropub.MockGithub.mock_ok_create_pr()

      params = %{
        "author" => "Author of the Comment",
        "original_page" => "https://some.url.fr/notes/2021/07/15/a-post/",
        "link" => "https://some-user-page.com/"
      }

      assert {:error, :missing_parameter} == Micropub.comment(params, now())
    end
  end

  describe "Micropub.publish/2" do
    test "valid access token with correct me and scope allows publish" do
      cache_token("valid_token", "create")
      mock(fn %{method: :put} -> {:ok, %Tesla.Env{status: 201, body: "{}"}} end)

      params = %{
        "type" => ["h-entry"],
        "properties" => %{"content" => ["sync test, please ignore"]}
      }

      assert {:ok, url} = Micropub.publish([authorization: "Bearer valid_token"], params)
      assert url =~ "sync-test-please-ignore"
    end

    test "unknown token returns error" do
      params = %{
        "type" => ["h-entry"],
        "properties" => %{"content" => ["some content"]}
      }

      assert {:error, :bad_token} =
               Micropub.publish([authorization: "Bearer unknown_token_xyz"], params)
    end

    test "token with insufficient scope returns error" do
      cache_token("scope_token", "delete")

      params = %{
        "type" => ["h-entry"],
        "properties" => %{"content" => ["some content"]}
      }

      assert {:error, :bad_token} =
               Micropub.publish([authorization: "Bearer scope_token"], params)
    end

    test "JSON format: mp-syndicate-to is normalized to syndicate_to" do
      cache_token("syndicate_token", "create")
      test_pid = self()

      mock(fn %{method: :put, body: body} ->
        send(test_pid, {:put_body, body})
        {:ok, %Tesla.Env{status: 201, body: "{}"}}
      end)

      params = %{
        "type" => ["h-entry"],
        "properties" => %{
          "content" => ["a note"],
          "mp-syndicate-to" => ["https://indieweb.social/@user"]
        }
      }

      {:ok, _} = Micropub.publish([authorization: "Bearer syndicate_token"], params)

      assert_received {:put_body, body}
      file_content = decode_github_content(body)
      assert file_content =~ ~s(syndicate_to = "https://indieweb.social/@user")
      refute file_content =~ "mp-syndicate-to"
      refute file_content =~ "properties"
    end

    test "JSON format: multi-value category is preserved as tags list" do
      cache_token("category_token", "create")
      test_pid = self()

      mock(fn %{method: :put, body: body} ->
        send(test_pid, {:put_body, body})
        {:ok, %Tesla.Env{status: 201, body: "{}"}}
      end)

      params = %{
        "type" => ["h-entry"],
        "properties" => %{
          "content" => ["tagged note"],
          "category" => ["elixir", "indieweb"]
        }
      }

      {:ok, _} = Micropub.publish([authorization: "Bearer category_token"], params)

      assert_received {:put_body, body}
      file_content = decode_github_content(body)
      assert file_content =~ ~s(tags = ["elixir", "indieweb"])
    end

    test "form-encoded format still works unchanged" do
      cache_token("form_token", "create")
      mock(fn %{method: :put} -> {:ok, %Tesla.Env{status: 201, body: "{}"}} end)

      params = %{"content" => "a form-encoded note", "h" => "entry"}

      assert {:ok, url} = Micropub.publish([authorization: "Bearer form_token"], params)
      assert url =~ "a-form-encoded-note"
    end
  end

  defp now() do
    # int value: 1422057007
    # Hugo value: 2015-01-24T00:50:07+01:00
    {:ok, fake_now, 0} = DateTime.from_iso8601("2015-01-23T23:50:07Z")
    fake_now
  end

  defp decode_github_content(body) do
    {:ok, body_map} = Jason.decode(body)
    Base.decode64!(body_map["content"], ignore: :whitespace)
  end
end
