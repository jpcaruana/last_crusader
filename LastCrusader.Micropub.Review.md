# `LastCrusader.Micropub.Review`
[🔗](https://github.com/jpcaruana/last_crusader/blob/main/lib/last_crusader/micropub/review.ex#L1)

Submits a file for review instead of publishing it directly: the file is committed
on a dedicated branch, and a pull/merge request is opened from it.

# `branch_name`

```elixir
@spec branch_name(String.t(), String.t()) :: String.t()
```

Name of the review branch for `filename`, readable by reviewers.

`filename` must be unique to the submission: the branch name is derived from it.

# `shorten`

```elixir
@spec shorten(String.t(), pos_integer()) :: String.t()
```

Puts `text` on one line and cuts it to `max_length` code points, which is what
GitHub and GitLab count (not graphemes).

# `submit`

```elixir
@spec submit(module(), String.t(), String.t(), String.t(), String.t()) ::
  {:ok, :submitted_for_review} | {:ko, atom(), any()}
```

Creates `branch`, commits `filename` on it and opens a review titled `title`.

The title is put on one line and shortened to fit GitHub and GitLab limits.

If anything fails after the branch was created, the branch is deleted so that a
failed submission leaves nothing behind. It is kept when the backend could not tell
whether the review was opened, since deleting the branch would close it.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
