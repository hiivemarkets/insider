defmodule Insider.Test.PollerClock do
  @moduledoc false

  # A poller clock (`Insider.Collector.Poller.Clock`) on which time stands
  # still and no timer fires by itself. Each timer the poller arms is sent to
  # the process that started the poller as
  # `{:poller_timer, poller, message, delay_ms}`, and only that process
  # delivers it, when it chooses. So a cycle starts when the test delivers its
  # `:scheduled_poll`, no deadline passes, and a probe ends with its worker's
  # own report however late the runtime runs the worker, or with the
  # `:probe_timeout` the test delivered first.

  @behaviour Insider.Collector.Poller.Clock

  # Whole: Elixir 1.17's assert_receive expands to a local flunk/1.
  import ExUnit.Assertions

  @impl true
  def monotonic_us, do: 0

  # Called in the poller, whose first ancestor started it, or in a test
  # that calls the poller's callbacks itself.
  @impl true
  def send_after(poller, message, delay_ms) do
    starter =
      case Process.get(:"$ancestors") do
        [starter | _ancestors] -> starter
        nil -> self()
      end

    send(starter, {:poller_timer, poller, message, delay_ms})
    make_ref()
  end

  @doc """
  Receives the next timer `poller` armed for a `kind` message
  (`:scheduled_poll`, `:probe_timeout`, or `:cleanup_timeout`) and returns
  its message. The bound only ends a test whose poller is stuck.
  """
  @spec next_timer(pid(), atom()) :: tuple()
  def next_timer(poller, kind) do
    assert_receive {:poller_timer, ^poller, message, _delay_ms}
                   when elem(message, 0) == kind,
                   5_000

    message
  end

  @doc "Delivers the next timer `poller` armed for a `kind` message."
  @spec fire(pid(), atom()) :: tuple()
  def fire(poller, kind), do: send(poller, next_timer(poller, kind))
end
