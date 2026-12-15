defmodule LastCrusader.Webmentions.RateLimiter do
  @moduledoc """
  Fixed-window rate limiter for received webmentions, keyed by client IP.

  Configured with `config :last_crusader, webmention_rate_limit: [limit: 10, window_ms: 60_000]`.
  """
  use GenServer

  @table __MODULE__
  @default [limit: 10, window_ms: 60_000]

  @doc false
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(_opts), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @doc "Counts a request for `key` and tells whether it stays within the limit of the current window."
  @spec allow?(term()) :: boolean()
  def allow?(key) do
    {limit, window_ms} = config()
    window = current_window(window_ms)
    :ets.update_counter(@table, {key, window}, 1, {{key, window}, 0}) <= limit
  end

  @impl true
  def init(nil) do
    :ets.new(@table, [:named_table, :public, :set, write_concurrency: true])
    schedule_purge()
    {:ok, nil}
  end

  @impl true
  def handle_info(:purge, state) do
    {_limit, window_ms} = config()
    window = current_window(window_ms)
    :ets.select_delete(@table, [{{{:_, :"$1"}, :_}, [{:<, :"$1", window}], [true]}])
    schedule_purge()
    {:noreply, state}
  end

  defp schedule_purge do
    {_limit, window_ms} = config()
    Process.send_after(self(), :purge, window_ms)
  end

  defp config do
    config = Application.get_env(:last_crusader, :webmention_rate_limit, @default)
    {Keyword.fetch!(config, :limit), Keyword.fetch!(config, :window_ms)}
  end

  defp current_window(window_ms), do: div(System.system_time(:millisecond), window_ms)
end
