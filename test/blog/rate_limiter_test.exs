defmodule Blog.RateLimiterTest do
  use ExUnit.Case, async: true

  alias Blog.RateLimiter

  defp key, do: {:test, make_ref()}

  test "allows up to the limit, then reports when the window resets" do
    key = key()

    assert :ok = RateLimiter.hit(key, 2, :timer.hours(1))
    assert :ok = RateLimiter.hit(key, 2, :timer.hours(1))
    assert {:error, retry_ms} = RateLimiter.hit(key, 2, :timer.hours(1))
    assert retry_ms in 0..:timer.hours(1)
  end

  test "counts each key separately" do
    {a, b} = {key(), key()}

    assert :ok = RateLimiter.hit(a, 1, :timer.hours(1))
    assert {:error, _} = RateLimiter.hit(a, 1, :timer.hours(1))
    assert :ok = RateLimiter.hit(b, 1, :timer.hours(1))
  end

  test "counts different window lengths on one key separately" do
    key = key()

    assert :ok = RateLimiter.hit(key, 1, :timer.minutes(1))
    assert :ok = RateLimiter.hit(key, 1, :timer.hours(1))
  end

  test "sweeps out windows that have ended" do
    ended = {key(), 1000, 1}
    current = {key(), :timer.hours(24), div(System.system_time(:millisecond), :timer.hours(24))}
    :ets.insert(RateLimiter, [{ended, 3}, {current, 3}])

    send(RateLimiter, :sweep)
    _ = :sys.get_state(RateLimiter)

    assert :ets.lookup(RateLimiter, ended) == []
    assert [_] = :ets.lookup(RateLimiter, current)
  end
end
