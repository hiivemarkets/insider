defmodule Insider.Live.Observed do
  @moduledoc false

  # The Lab observer's entry point on the target node. The observer calls
  # `call(:digest, [session_id, options])` over `:erpc` in place of
  # `Insider.Live.digest(session_id, options)`: the same operation with the
  # same arguments and result, except that the commands the result suggests
  # are observer command lines (`Insider.Live.Command`), which the observer
  # then prints in the form it was run with. A direct caller of
  # `Insider.Live` gets Elixir calls instead.
  #
  # Each operation the observer calls has its own clause, so nothing else
  # can be reached through here.

  alias Insider.Live
  alias Insider.Live.Command

  @doc "`Insider.Live.function(arguments…)`, with observer command lines."
  @spec call(atom(), list()) :: term()
  def call(function, arguments), do: Command.within(:observer, fn -> run(function, arguments) end)

  defp run(:alloc, [options]), do: Live.alloc(options)
  defp run(:amend, [session_id, options]), do: Live.amend(session_id, options)
  defp run(:baseline, [session_id, options]), do: Live.baseline(session_id, options)
  defp run(:bin_leak, [options]), do: Live.bin_leak(options)
  defp run(:changes, [session_id, options]), do: Live.changes(session_id, options)
  defp run(:digest, [session_id, options]), do: Live.digest(session_id, options)
  defp run(:discover, [options]), do: Live.discover(options)

  defp run(:events_since, [session_id, cursor, options]),
    do: Live.events_since(session_id, cursor, options)

  defp run(:handoff_record, [session_id]), do: Live.handoff_record(session_id)
  defp run(:ingest_spans, [session_id, spans]), do: Live.ingest_spans(session_id, spans)
  defp run(:mark, [session_id, options]), do: Live.mark(session_id, options)
  defp run(:marks, [session_id, options]), do: Live.marks(session_id, options)
  defp run(:mutations, [session_id, options]), do: Live.mutations(session_id, options)
  defp run(:ports, [options]), do: Live.ports(options)
  defp run(:process, [options]), do: Live.process(options)
  defp run(:renew, [session_id]), do: Live.renew(session_id)
  defp run(:reports, []), do: Live.reports()
  defp run(:start, [options]), do: Live.start(options)
  defp run(:status, [session_id]), do: Live.status(session_id)
  defp run(:stop, [session_id]), do: Live.stop(session_id)
  defp run(:stop, [session_id, options]), do: Live.stop(session_id, options)
  defp run(:timeline, [session_id, options]), do: Live.timeline(session_id, options)

  defp run(:trace, [session_id, trace_id, options]),
    do: Live.trace(session_id, trace_id, options)

  defp run(:trends, [session_id, options]), do: Live.trends(session_id, options)
end
