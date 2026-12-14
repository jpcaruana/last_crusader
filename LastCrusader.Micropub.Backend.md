# `LastCrusader.Micropub.Backend`
[🔗](https://github.com/jpcaruana/last_crusader/blob/main/lib/last_crusader/micropub/backend.ex#L1)

Behaviour for git backends used to persist Hugo post files.

Branches are created from, and reviews target, the backend's configured branch.

# `create_branch`

```elixir
@callback create_branch(branch :: String.t()) :: :ok | {:ko, atom(), any()}
```

# `delete_branch`

```elixir
@callback delete_branch(branch :: String.t()) :: :ok | {:ko, atom(), any()}
```

# `get_file`

```elixir
@callback get_file(filename :: String.t()) :: {:ok, String.t()} | {:ko, atom(), any()}
```

# `new_file`

```elixir
@callback new_file(filename :: String.t(), content :: String.t()) ::
  {:ok, :content_created} | {:ko, atom(), any()}
```

# `new_file`

```elixir
@callback new_file(filename :: String.t(), content :: String.t(), branch :: String.t()) ::
  {:ok, :content_created} | {:ko, atom(), any()}
```

# `open_review`

```elixir
@callback open_review(branch :: String.t(), title :: String.t()) ::
  :ok | {:ko, atom(), any()}
```

Opens a pull/merge request from `branch`.

Returns `{:ko, :unknown_outcome, reason}` when no answer or a server error came back:
the request may have been opened anyway.

# `update_file`

```elixir
@callback update_file(filename :: String.t(), content :: String.t()) ::
  {:ok, :content_updated} | {:ko, atom(), any()}
```

---

*Consult [api-reference.md](api-reference.md) for complete listing*
