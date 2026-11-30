defmodule Insider.Test.LiveTick do
  @moduledoc false

  # The live owner's push tick (`Insider.Live.Owner`, every 500 ms while
  # the session keeps traces or mutations or has a subscriber) observes
  # the session: it pushes and sweeps, and in a denied environment it
  # revokes the session, as the next gated call would. A test that changes
  # the environment and asserts what one call does holds the tick first;
  # otherwise a tick queued ahead of that call acts in its place.

  # Cancels the tick's timer and keeps its reference in the owner's state,
  # so no new tick is armed until the session ends. A timer that already
  # fired has sent its `:push`; the owner takes it from its mailbox here,
  # unhandled. `push_timer` must be armed: a session without a tick holds
  # nothing, and the match fails the test instead of claiming a hold.
  @spec hold() :: :ok
  def hold do
    :sys.replace_state(Insider.Live.Owner, fn %{push_timer: timer} = state
                                              when is_reference(timer) ->
      if Process.cancel_timer(timer) == false do
        receive do
          :push -> :ok
        end
      end

      state
    end)

    :ok
  end
end
