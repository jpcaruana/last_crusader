# `LastCrusader.Micropub.GitLab`
[🔗](https://github.com/jpcaruana/last_crusader/blob/main/lib/last_crusader/micropub/gitlab.ex#L1)

  Posts content to GitLab

# `create_branch`

```elixir
@spec create_branch(String.t()) :: :ok | {:ko, atom(), any()}
```

shortcut for `create_branch/5`

Uses `Application.get_env/2` for default parameters.

# `create_branch`

```elixir
@spec create_branch(String.t(), String.t(), String.t(), String.t(), String.t()) ::
  :ok | {:ko, atom(), any()}
```

Creates `branch` from `base_branch`

# `delete_branch`

```elixir
@spec delete_branch(String.t()) :: :ok | {:ko, atom(), any()}
```

shortcut for `delete_branch/4`

Uses `Application.get_env/2` for default parameters.

# `delete_branch`

```elixir
@spec delete_branch(String.t(), String.t(), String.t(), String.t()) ::
  :ok | {:ko, atom(), any()}
```

Deletes `branch`

# `get_file`

```elixir
@spec get_file(String.t(), String.t(), String.t(), String.t(), String.t()) ::
  {:ko, atom(), any()} | {:ok, String.t()}
```

Gets file content from GitLab

# `new_file`

```elixir
@spec new_file(String.t(), String.t(), String.t()) ::
  {:ko, atom(), any()} | {:ok, :content_created}
```

shortcut for `new_file/6`, on the given branch

Uses `Application.get_env/2` for default parameters.

# `new_file`

```elixir
@spec new_file(String.t(), String.t(), String.t(), String.t(), String.t(), String.t()) ::
  {:ko, atom(), any()} | {:ok, :content_created}
```

Creates a commit with the filecontent to GitLab

# `open_review`

```elixir
@spec open_review(String.t(), String.t()) :: :ok | {:ko, atom(), any()}
```

shortcut for `open_review/6`

Uses `Application.get_env/2` for default parameters.

# `open_review`

```elixir
@spec open_review(
  String.t(),
  String.t(),
  String.t(),
  String.t(),
  String.t(),
  String.t()
) ::
  :ok | {:ko, atom(), any()}
```

Opens a merge request from `branch` to `base_branch`. The branch is removed once merged.

# `update_file`

```elixir
@spec update_file(
  String.t(),
  String.t(),
  String.t(),
  String.t(),
  String.t(),
  String.t()
) ::
  {:ko, atom(), any()} | {:ok, :content_updated}
```

Updates a file on GitLab

---

*Consult [api-reference.md](api-reference.md) for complete listing*
