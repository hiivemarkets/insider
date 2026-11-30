defmodule Insider.Live.JSON do
  @moduledoc """
  `Insider.Live` operations that each return one canonical JSON binary.

  A success is `{"ok":...}` and a failure is `{"error":...}`. Object keys are
  sorted and the output has no insignificant whitespace, so it is stable for
  machine-readable transports such as a Tidewave `project_eval` result.

  The calls a result suggests (a mark's `"next"`, hint and anomaly
  `"command"`s, the `Next:` lines of a human `"text"`) name this module,
  such as `Insider.Live.JSON.digest("live-1", %{"since" => "mark"})`.

  [Tidewave `project_eval`](docs/live/live-api-and-transports.md#tidewave-project_eval)
  shows how to load Insider into a Phoenix development server and call these
  functions.
  """

  alias Insider.Event.Canonical
  alias Insider.Live
  alias Insider.Live.Command

  @doc "See `Insider.Live.capabilities/0`."
  @spec capabilities() :: binary()
  def capabilities, do: encode({:ok, Live.capabilities()})

  @doc "See `Insider.Live.welcome/1`."
  @spec welcome(map()) :: binary()
  def welcome(options \\ %{}) do
    case Live.welcome(options) do
      {:error, _error} = invalid -> encode(invalid)
      document -> encode({:ok, document})
    end
  end

  @doc "See `Insider.Live.discover/1`."
  @spec discover(map()) :: binary()
  def discover(options \\ %{}), do: json(fn -> Live.discover(options) end)

  @doc "See `Insider.Live.process/1`."
  @spec process(map()) :: binary()
  def process(options), do: json(fn -> Live.process(options) end)

  @doc "See `Insider.Live.bin_leak/1`."
  @spec bin_leak(map()) :: binary()
  def bin_leak(options \\ %{}), do: json(fn -> Live.bin_leak(options) end)

  @doc "See `Insider.Live.ports/1`."
  @spec ports(map()) :: binary()
  def ports(options \\ %{}), do: json(fn -> Live.ports(options) end)

  @doc "See `Insider.Live.alloc/1`."
  @spec alloc(map()) :: binary()
  def alloc(options \\ %{}), do: json(fn -> Live.alloc(options) end)

  @doc "See `Insider.Live.start/1`."
  @spec start(map()) :: binary()
  def start(options), do: json(fn -> Live.start(options) end)

  @doc "See `Insider.Live.events_since/3`."
  @spec events_since(String.t(), non_neg_integer() | String.t(), map()) :: binary()
  def events_since(session_id, cursor, options \\ %{}),
    do: json(fn -> Live.events_since(session_id, cursor, options) end)

  @doc "See `Insider.Live.digest/2`."
  @spec digest(String.t(), map()) :: binary()
  def digest(session_id, options \\ %{}), do: json(fn -> Live.digest(session_id, options) end)

  @doc "See `Insider.Live.mark/2`."
  @spec mark(String.t(), map()) :: binary()
  def mark(session_id, options), do: json(fn -> Live.mark(session_id, options) end)

  @doc "See `Insider.Live.marks/2`."
  @spec marks(String.t(), map()) :: binary()
  def marks(session_id, options \\ %{}), do: json(fn -> Live.marks(session_id, options) end)

  @doc "See `Insider.Live.trace/3`."
  @spec trace(String.t(), String.t(), map()) :: binary()
  def trace(session_id, trace_id, options \\ %{}),
    do: json(fn -> Live.trace(session_id, trace_id, options) end)

  @doc "See `Insider.Live.baseline/2`."
  @spec baseline(String.t(), map()) :: binary()
  def baseline(session_id, options \\ %{}), do: json(fn -> Live.baseline(session_id, options) end)

  @doc "See `Insider.Live.mutations/2`."
  @spec mutations(String.t(), map()) :: binary()
  def mutations(session_id, options \\ %{}),
    do: json(fn -> Live.mutations(session_id, options) end)

  @doc "See `Insider.Live.changes/2`."
  @spec changes(String.t(), map()) :: binary()
  def changes(session_id, options \\ %{}), do: json(fn -> Live.changes(session_id, options) end)

  @doc "See `Insider.Live.timeline/2`."
  @spec timeline(String.t(), map()) :: binary()
  def timeline(session_id, options), do: json(fn -> Live.timeline(session_id, options) end)

  @doc "See `Insider.Live.trends/2`."
  @spec trends(String.t(), map()) :: binary()
  def trends(session_id, options \\ %{}), do: json(fn -> Live.trends(session_id, options) end)

  @doc "See `Insider.Live.renew/1`."
  @spec renew(String.t()) :: binary()
  def renew(session_id), do: json(fn -> Live.renew(session_id) end)

  @doc "See `Insider.Live.status/1`."
  @spec status(String.t()) :: binary()
  def status(session_id), do: json(fn -> Live.status(session_id) end)

  @doc "See `Insider.Live.stop/2`."
  @spec stop(String.t(), map()) :: binary()
  def stop(session_id, options \\ %{}), do: json(fn -> Live.stop(session_id, options) end)

  @doc "See `Insider.Live.amend/2`."
  @spec amend(String.t(), map()) :: binary()
  def amend(session_id, options), do: json(fn -> Live.amend(session_id, options) end)

  @doc "See `Insider.Live.handoff_record/1`."
  @spec handoff_record(String.t()) :: binary()
  def handoff_record(session_id), do: json(fn -> Live.handoff_record(session_id) end)

  @doc "See `Insider.Live.subscribe/3`."
  @spec subscribe(String.t(), pid(), map()) :: binary()
  def subscribe(session_id, pid, options \\ %{}),
    do: json(fn -> Live.subscribe(session_id, pid, options) end)

  @doc "See `Insider.Live.unsubscribe/2`."
  @spec unsubscribe(String.t(), pid()) :: binary()
  def unsubscribe(session_id, pid), do: json(fn -> Live.unsubscribe(session_id, pid) end)

  @doc "See `Insider.Live.ingest_spans/2`."
  @spec ingest_spans(String.t(), [map()]) :: binary()
  def ingest_spans(session_id, spans), do: json(fn -> Live.ingest_spans(session_id, spans) end)

  @doc "See `Insider.Live.report/1`."
  @spec report(map()) :: binary()
  def report(options), do: json(fn -> Live.report(options) end)

  @doc "See `Insider.Live.reports/0`."
  @spec reports() :: binary()
  def reports, do: json(fn -> Live.reports() end)

  # Every operation runs with the calls it suggests named through this
  # module (`Insider.Live.Command`).
  defp json(operation), do: encode(Command.within(__MODULE__, operation))

  defp encode({:ok, value}), do: Canonical.encode(%{"ok" => value})
  defp encode({:error, error}), do: Canonical.encode(%{"error" => error})
end
