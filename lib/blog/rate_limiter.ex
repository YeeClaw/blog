defmodule Blog.RateLimiter do
  @moduledoc """
  Counts actions per key in fixed time windows, in memory.

  Each `hit/3` adds one to the count for `key` in the current window and says
  whether the count is still within `limit`. Counts live in an ETS table, so
  callers update them directly without a message to this process. The process
  only owns the table and sweeps out finished windows.

  Counts reset when the node restarts, and each node counts on its own. That
  suits one small server: it stops floods, not a patient attacker.
  """
  use GenServer

  @table __MODULE__
  @sweep_every :timer.minutes(1)

  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Records one action for `key` and checks it against `limit` actions per
  `window_ms`. Returns `:ok`, or `{:error, retry_after_ms}` once the limit is
  passed: the time until the window resets.
  """
  @spec hit(term(), pos_integer(), pos_integer()) :: :ok | {:error, non_neg_integer()}
  def hit(key, limit, window_ms) do
    now = System.system_time(:millisecond)
    window = div(now, window_ms)
    # window_ms is part of the key so limits with different windows on the same
    # key (5 a minute and 20 an hour, say) keep separate counts.
    count =
      :ets.update_counter(@table, {key, window_ms, window}, 1, {{key, window_ms, window}, 0})

    if count <= limit, do: :ok, else: {:error, (window + 1) * window_ms - now}
  end

  @impl true
  def init(_opts) do
    :ets.new(@table, [:named_table, :public, :set, write_concurrency: true])
    schedule_sweep()
    {:ok, nil}
  end

  @impl true
  def handle_info(:sweep, state) do
    now = System.system_time(:millisecond)

    # Deletes every {{key, window_ms, window}, count} whose window has ended,
    # that is where (window + 1) * window_ms <= now.
    :ets.select_delete(@table, [
      {{{:_, :"$1", :"$2"}, :_}, [{:"=<", {:*, {:+, :"$2", 1}, :"$1"}, now}], [true]}
    ])

    schedule_sweep()
    {:noreply, state}
  end

  defp schedule_sweep, do: Process.send_after(self(), :sweep, @sweep_every)
end
