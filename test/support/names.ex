defmodule Insider.Test.Names do
  @moduledoc false

  # A registered name outlives the test that took it until its holder has
  # exited. ExUnit counts a test as finished when its process reports the
  # result, and runs the next test's setup without waiting for that process
  # to exit, so the next test can find a name its predecessor registered
  # still taken. The VM unregisters a process's name before it delivers the
  # process's `:DOWN`, so waiting for the `:DOWN` is waiting for the name.
  #
  # Every wait here has no timeout of its own: it runs in a test, a setup,
  # or an `on_exit` callback, and ExUnit's per-test timeout (60 s by
  # default) bounds each of those and fails the test with the stack of the
  # wait that never ended.

  @doc """
  Registers the calling process under `name` once the name's previous
  holder, typically the process of the test before this one, has exited.
  A holder that never exits makes the test time out here.
  """
  @spec register_self(atom()) :: true
  def register_self(name) do
    case Process.whereis(name) do
      holder when is_pid(holder) -> await_exit(holder)
      _free -> :ok
    end

    Process.register(self(), name)
  end

  @doc "Kills `pid` and returns once it has exited, so its name is free."
  @spec kill(pid()) :: :ok
  def kill(pid) do
    Process.exit(pid, :kill)
    await_exit(pid)
  end

  @doc "Returns once `pid` has exited, at once when it already has."
  @spec await_exit(pid()) :: :ok
  def await_exit(pid) do
    monitor = Process.monitor(pid)
    receive do: ({:DOWN, ^monitor, :process, ^pid, _reason} -> :ok)
  end
end
