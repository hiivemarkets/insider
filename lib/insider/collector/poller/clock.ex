defmodule Insider.Collector.Poller.Clock do
  @moduledoc false

  # The time a poller's cycles run on: the cycle deadline, each probe's start
  # and timeout, the cleanup wait, a process scan's deadlines, and the timers
  # that end them. This module is the node's monotonic clock and
  # `Process.send_after/3`; a poller on it reads both directly, never through
  # this module. The `:clock` option substitutes another module, so a test
  # decides when a deadline passes instead of racing the runtime's
  # scheduling of the probe worker; a Session refuses it from a host. A
  # quiesce deadline is its caller's and an event's time is the node's, so
  # neither runs on this clock.

  @callback monotonic_us() :: integer()
  @callback send_after(pid(), term(), non_neg_integer()) :: reference()

  @spec monotonic_us() :: integer()
  def monotonic_us, do: System.monotonic_time(:microsecond)

  @spec send_after(pid(), term(), non_neg_integer()) :: reference()
  def send_after(pid, message, milliseconds), do: Process.send_after(pid, message, milliseconds)
end
