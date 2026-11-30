defmodule BlogWeb.Throttle do
  @moduledoc """
  The limits on what one reader can do in the discussion, counted per IP
  address by `Blog.RateLimiter`.

  Comments and replies share one budget; reactions have their own, larger
  one because toggling is cheap and readers change their minds.
  """

  @limits %{
    comment: [{5, :timer.minutes(1)}, {20, :timer.hours(1)}],
    reaction: [{30, :timer.minutes(1)}]
  }

  @type action :: :comment | :reaction

  @doc """
  Counts one `action` by `who` (an IP address) against every limit for it.
  Returns `:ok`, or `{:error, message}` with a line to show the reader.
  """
  @spec check(action(), String.t()) :: :ok | {:error, String.t()}
  def check(action, who) do
    Enum.reduce_while(@limits[action], :ok, fn {limit, window_ms}, :ok ->
      case Blog.RateLimiter.hit({action, who}, limit, window_ms) do
        :ok -> {:cont, :ok}
        {:error, retry_ms} -> {:halt, {:error, message(action, retry_ms)}}
      end
    end)
  end

  defp message(:comment, retry_ms), do: "slow down: you can comment again #{wait(retry_ms)}."
  defp message(:reaction, retry_ms), do: "slow down: you can react again #{wait(retry_ms)}."

  @minute :timer.minutes(1)

  defp wait(ms) when ms <= @minute, do: "in #{max(div(ms, 1000), 1)} seconds"
  defp wait(ms), do: "in #{div(ms + @minute - 1, @minute)} minutes"
end
