defmodule LastCrusader.Micropub.ApiResponse do
  @moduledoc """
  Checks the responses of the git forge APIs (GitHub, GitLab) and logs failures.

  A failure is `{:status, status, body}` or `{:no_answer, reason}`. It never holds the
  `Tesla.Env`, whose client carries the API credentials.
  """

  require Logger

  @type failure :: {:status, pos_integer(), any()} | {:no_answer, any()}

  @doc """
  Returns the response when its status is one of `expected_statuses`.
  """
  @spec expect(Tesla.Env.result(), [pos_integer()], String.t()) ::
          {:ok, Tesla.Env.t()} | {:ko, :api_error, failure()}
  def expect({:ok, %Tesla.Env{status: status} = response}, expected_statuses, action) do
    if status in expected_statuses,
      do: {:ok, response},
      else: fail(:api_error, {:status, status, response.body}, action)
  end

  def expect({:error, reason}, _expected_statuses, action),
    do: fail(:api_error, {:no_answer, reason}, action)

  @doc """
  Checks the response to a pull/merge request creation.

  A server error or no answer at all does not tell whether the request was opened:
  this is reported as `:unknown_outcome`.
  """
  @spec expect_review_opened(Tesla.Env.result(), String.t()) ::
          :ok | {:ko, :api_error | :unknown_outcome, failure()}
  def expect_review_opened({:ok, %Tesla.Env{status: 201}}, _action), do: :ok

  def expect_review_opened({:ok, %Tesla.Env{status: status, body: body}}, action)
      when status >= 500,
      do: fail(:unknown_outcome, {:status, status, body}, action)

  def expect_review_opened({:error, reason}, action),
    do: fail(:unknown_outcome, {:no_answer, reason}, action)

  def expect_review_opened(response, action), do: expect(response, [201], action)

  defp fail(kind, failure, action) do
    Logger.error("Error while #{action}: #{inspect(failure)}")
    {:ko, kind, failure}
  end
end
