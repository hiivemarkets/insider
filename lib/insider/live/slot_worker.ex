defmodule Insider.Live.SlotWorker do
  @moduledoc false

  # The bounded worker that a discovery scan (`Insider.Live.Discovery`) and a
  # one-shot inspection (`Insider.Live.Inspect`) each run in. The worker
  # takes one of `slots` by registering under its name, so at most
  # `length(slots)` run at once, and another caller is `busy` at once. It runs
  # under a heap limit that kills it when exceeded. The caller waits at most
  # `await_ms` for its reply. A worker that exits is `unavailable`, and one
  # that is late is killed and is a `timeout`.
  #
  # The worker holds its slot until it exits, so the call also waits for
  # the exit, and a caller's next call does not find its own last worker's
  # slot taken. A worker exits as soon as it has replied, so the call waits
  # for that exit only until the reply deadline (`await_ms` from the start),
  # then kills the worker; the work is done by then. A killed worker runs
  # none of its own code, so the call waits for it at most `@exit_grace_ms`
  # more: only a scheduler (or a dirty NIF the worker is inside) delays it.
  # A call therefore returns within `await_ms + @exit_grace_ms`. When the
  # grace passes first, the call still answers what it would have (the
  # result, or `timeout`), but the slot is free only once the worker is
  # gone, and a next call can be `busy` until then.

  alias Insider.Live.Error

  @exit_grace_ms 500

  @doc """
  Runs `work` in a worker holding one of `slots` and returns its result.
  Options: `:slots` (the registered names), `:heap_words` (the worker's
  `max_heap_size`), `:include_shared_binaries` (whether off-heap binaries
  count toward it), and `:await_ms`. `:after_reply` exists for tests only:
  a function the worker runs after its reply, so it can outlive it.
  """
  @spec run((-> result), keyword()) :: result | {:error, map()} when result: term()
  def run(work, options) when is_function(work, 0) do
    reply_to = :erlang.alias([:explicit_unalias])
    slots = Keyword.fetch!(options, :slots)
    after_reply = Keyword.get(options, :after_reply, fn -> :ok end)
    await_ms = Keyword.fetch!(options, :await_ms)
    deadline = System.monotonic_time(:millisecond) + await_ms

    {pid, monitor} =
      :erlang.spawn_opt(fn -> work(reply_to, slots, work, after_reply) end, [
        :monitor,
        {:max_heap_size,
         %{
           size: Keyword.fetch!(options, :heap_words),
           kill: true,
           include_shared_binaries: Keyword.fetch!(options, :include_shared_binaries),
           error_logger: false
         }}
      ])

    receive do
      {^reply_to, result} ->
        true = :erlang.unalias(reply_to)
        remaining = max(deadline - System.monotonic_time(:millisecond), 0)
        if not exited?(pid, monitor, remaining), do: kill(pid, monitor)
        result

      {:DOWN, ^monitor, :process, ^pid, _reason} ->
        true = :erlang.unalias(reply_to)
        {:error, Error.new("unavailable")}
    after
      await_ms ->
        true = :erlang.unalias(reply_to)
        kill(pid, monitor)
        {:error, Error.new("timeout")}
    end
  end

  defp kill(pid, monitor) do
    Process.exit(pid, :kill)
    if not exited?(pid, monitor, @exit_grace_ms), do: Process.demonitor(monitor, [:flush])
    :ok
  end

  defp exited?(pid, monitor, timeout_ms) do
    receive do
      {:DOWN, ^monitor, :process, ^pid, _reason} -> true
    after
      timeout_ms -> false
    end
  end

  defp work(reply_to, slots, work, after_reply) do
    result =
      if Enum.any?(slots, &register/1),
        do: work.(),
        else: {:error, Error.new("busy")}

    send(reply_to, {reply_to, result})
    after_reply.()
  end

  defp register(name) do
    Process.register(self(), name)
  rescue
    ArgumentError -> false
  end
end
