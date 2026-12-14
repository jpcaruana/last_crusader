defmodule LastCrusader.Micropub.ApiResponseTest do
  use ExUnit.Case, async: true
  alias LastCrusader.Micropub.ApiResponse

  defp response(status, body \\ %{"message" => "some message"}),
    do: {:ok, %Tesla.Env{status: status, body: body}}

  describe "ApiResponse.expect/3" do
    test "returns the response when its status is expected" do
      assert {:ok, %Tesla.Env{status: 201}} =
               ApiResponse.expect(response(201), [200, 201], "acting")
    end

    test "fails on an unexpected status" do
      assert ApiResponse.expect(response(422), [200, 201], "acting") ==
               {:ko, :api_error, {:status, 422, %{"message" => "some message"}}}
    end

    test "fails when no answer came back" do
      assert ApiResponse.expect({:error, :timeout}, [200], "acting") ==
               {:ko, :api_error, {:no_answer, :timeout}}
    end

    test "never carries the request credentials in the failure" do
      client = Tesla.client([{Tesla.Middleware.Headers, [{"Authorization", "Bearer s3cr3t"}]}])
      env = %Tesla.Env{status: 401, body: "Bad credentials", __client__: client}

      {:ko, :api_error, failure} = ApiResponse.expect({:ok, env}, [200], "acting")

      refute inspect(failure) =~ "s3cr3t"
    end
  end

  describe "ApiResponse.expect_review_opened/2" do
    test "succeeds when the review was created" do
      assert ApiResponse.expect_review_opened(response(201), "opening") == :ok
    end

    test "fails when the review was refused" do
      assert ApiResponse.expect_review_opened(response(422), "opening") ==
               {:ko, :api_error, {:status, 422, %{"message" => "some message"}}}
    end

    test "cannot tell the outcome after a server error" do
      assert ApiResponse.expect_review_opened(response(502, ""), "opening") ==
               {:ko, :unknown_outcome, {:status, 502, ""}}
    end

    test "cannot tell the outcome when no answer came back" do
      assert ApiResponse.expect_review_opened({:error, :timeout}, "opening") ==
               {:ko, :unknown_outcome, {:no_answer, :timeout}}
    end
  end
end
