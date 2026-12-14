# `LastCrusader.Micropub.GitHub`
[🔗](https://github.com/jpcaruana/last_crusader/blob/main/lib/last_crusader/micropub/github.ex#L1)

  Posts content to github

# `create_branch`

```elixir
@spec create_branch(String.t()) :: :ok | {:ko, atom(), any()}
```

shortcut for `create_branch/5`

Uses `Application.get_env/2` for default parameters.

# `create_branch`

```elixir
@spec create_branch(map(), String.t(), String.t(), String.t(), String.t()) ::
  :ok | {:ko, atom(), any()}
```

Creates `branch` from the head of `base_branch`

# `delete_branch`

```elixir
@spec delete_branch(String.t()) :: :ok | {:ko, atom(), any()}
```

shortcut for `delete_branch/4`

Uses `Application.get_env/2` for default parameters.

# `delete_branch`

```elixir
@spec delete_branch(map(), String.t(), String.t(), String.t()) ::
  :ok | {:ko, atom(), any()}
```

Deletes `branch`

# `get_file`

```elixir
@spec get_file(String.t()) :: {:ko, atom(), any()} | {:ok, any()}
```

shortcut for `get_file/5`

Uses `Application.get_env/2` for default parameters.

# `get_file`

```elixir
@spec get_file(map(), String.t(), String.t(), String.t(), String.t()) ::
  {:ko, atom(), any()} | {:ok, any()}
```

Gets file content from GitHub

# `new_file`

```elixir
@spec new_file(String.t(), String.t()) :: {:ko, atom(), any()} | {:ok, any()}
```

shortcut for `new_file/6`

Uses `Application.get_env/2` for default parameters.

# `new_file`

```elixir
@spec new_file(String.t(), String.t(), String.t()) ::
  {:ko, atom(), any()} | {:ok, any()}
```

shortcut for `new_file/6`, on the given branch

Uses `Application.get_env/2` for default parameters.

# `new_file`

```elixir
@spec new_file(map(), String.t(), String.t(), String.t(), String.t(), String.t()) ::
  {:ko, atom(), any()} | {:ok, any()}
```

Creates a commit with the filecontent to GitHub

# `open_review`

```elixir
@spec open_review(String.t(), String.t()) :: :ok | {:ko, atom(), any()}
```

shortcut for `open_review/6`

Uses `Application.get_env/2` for default parameters.

# `open_review`

```elixir
@spec open_review(map(), String.t(), String.t(), String.t(), String.t(), String.t()) ::
  :ok | {:ko, atom(), any()}
```

Opens a pull request from `branch` to `base_branch`

# `update_file`

```elixir
@spec update_file(String.t(), String.t()) :: {:ko, atom(), any()} | {:ok, any()}
```

shortcut for `update_file/6`

Uses `Application.get_env/2` for default parameters.

# `update_file`

```elixir
@spec update_file(map(), String.t(), String.t(), String.t(), String.t(), String.t()) ::
  {:ko, atom(), any()} | {:ok, any()}
```

Updates a file on GitHub

---

*Consult [api-reference.md](api-reference.md) for complete listing*
