defmodule Blog.RateLimiter do
  @moduledoc """
  Counts actions per key over a sliding window, in memory, using Hammer's ETS
  backend.

  A sliding window counts the last `scale` milliseconds from any moment, so
  a burst can't double up across a window boundary the way it can with fixed
  windows. Refused hits are not counted.

  Counts reset when the node restarts, and each node counts on its own. That
  suits one small server: it stops floods, not a patient attacker.
  """
  use Hammer, backend: :ets, algorithm: :sliding_window
end
