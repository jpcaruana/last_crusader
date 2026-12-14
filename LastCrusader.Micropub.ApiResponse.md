# `LastCrusader.Micropub.ApiResponse`
[🔗](https://github.com/jpcaruana/last_crusader/blob/main/lib/last_crusader/micropub/api_response.ex#L1)

Checks the responses of the git forge APIs (GitHub, GitLab) and logs failures.

A failure is `{:status, status, body}` or `{:no_answer, reason}`. It never holds the
`Tesla.Env`, whose client carries the API credentials.

# `failure`

```elixir
@type failure() :: {:status, pos_integer(), any()} | {:no_answer, any()}
```

# `expect`

```elixir
@spec expect(Tesla.Env.result(), [pos_integer()], String.t()) ::
  {:ok, Tesla.Env.t()} | {:ko, :api_error, failure()}
```

Returns the response when its status is one of `expected_statuses`.

# `expect_review_opened`

```elixir
@spec expect_review_opened(Tesla.Env.result(), String.t()) ::
  :ok | {:ko, :api_error | :unknown_outcome, failure()}
```

Checks the response to a pull/merge request creation.

A server error or no answer at all does not tell whether the request was opened:
this is reported as `:unknown_outcome`.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
