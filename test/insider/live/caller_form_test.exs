defmodule Insider.Live.CallerFormTest do
  # What a caller in the node is told: an options map in a positional
  # argument's place is refused with the corrected call, a malformed
  # enum-like option lists what it accepts, and the commands a result
  # suggests are Elixir calls, unless the Lab observer called. One collector
  # session is global per node, so this module cannot run in parallel with
  # other session users.
  use ExUnit.Case, async: false

  alias Insider.Collector.Session.Manager
  alias Insider.Live
  alias Insider.Live.Observed

  @logger %{"components" => ["logger"]}

  setup do
    on_exit(fn ->
      case Live.capabilities()["active_session_id"] do
        nil -> :ok
        id -> Live.stop(id, %{"force" => true})
      end

      assert_eventually(fn -> match?(%{active: nil}, :sys.get_state(Manager)) end)
    end)

    :ok
  end

  defp json(binary), do: Jason.decode!(binary)

  describe "an options map in a positional argument's place" do
    test "in the cursor's place is invalid_cursor naming the signature, with the corrected call" do
      assert {:error, error} = Live.events_since("live-1", %{"cursor" => 4, "limit" => 100})

      assert %{
               "code" => "invalid_cursor",
               "signature" => "events_since(session_id, cursor, options)",
               "hint" => ~s|Insider.Live.events_since("live-1", 4, %{"limit" => 100})|
             } = error

      assert error["message"] =~ "the cursor argument is an options map"
      assert error["message"] =~ "events_since(session_id, cursor, options)"

      # The receipt keys every invalid_cursor carries are kept, nil.
      assert Map.fetch!(error, "oldest_receipt") == nil
      assert Map.fetch!(error, "next_receipt") == nil
    end

    test "masks credentials the hint would echo" do
      assert {:error, %{"hint" => hint}} =
               Live.events_since("live-1", %{"cursor" => "mark:password=review-secret"})

      refute hint =~ "review-secret"

      assert {:error, %{"hint" => hint}} =
               Live.mark(%{"session_id" => "live-1", "label" => "token=hunter2-secret"}, %{})

      refute hint =~ "hunter2-secret"
    end

    test "masks secrets nested in keyword lists, and never echoes a struct or a tuple" do
      assert {:error, %{"hint" => hint}} =
               Live.events_since("live-1", cursor: 0, view: [password: "review-secret"])

      refute hint =~ "review-secret"
      assert {:ok, _quoted} = Code.string_to_quoted(hint)

      assert %{"error" => %{"hint" => json_hint}} =
               Jason.decode!(
                 Live.JSON.events_since("live-1", cursor: 0, view: [password: "review-secret"])
               )

      refute json_hint =~ "review-secret"

      assert {:error, %{"hint" => hint}} =
               Live.events_since("live-1", %{
                 "cursor" => 0,
                 "struct" => URI.parse("https://user:struct-secret@example.com"),
                 "tuple" => {:token, "tuple-secret", 1},
                 "pid" => self()
               })

      refute hint =~ "struct-secret"
      refute hint =~ "tuple-secret"
      refute hint =~ "#PID"
      assert {:ok, _quoted} = Code.string_to_quoted(hint)
    end

    test "a very large map gives a bounded, generic hint, quickly" do
      huge = Map.new(1..100_000, &{"key#{&1}", &1})

      {microseconds, {:error, error}} =
        :timer.tc(fn -> Live.events_since("live-1", Map.put(huge, "cursor", 4)) end)

      assert microseconds < 500_000
      assert error["code"] == "invalid_cursor"
      assert error["hint"] == ~s|Insider.Live.events_since("live-1", 0, %{})|
      assert error["hint_note"] =~ "too large"

      deep = Enum.reduce(1..50, %{"cursor" => 4}, &%{"level#{&1}" => &2})
      assert {:error, %{"hint_note" => _note, "hint" => hint}} = Live.events_since("live-1", deep)
      assert byte_size(hint) < 200
    end

    test "builds the hint from a keyword list, a mark cursor, and options given third" do
      assert {:error, %{"hint" => hint}} = Live.events_since("live-1", cursor: "mark", limit: 5)
      assert hint == ~s|Insider.Live.events_since("live-1", "mark", %{"limit" => 5})|

      # A cursor the map holds that is not a cursor is left out, and the hint
      # reads from the start.
      assert {:error, %{"hint" => hint}} =
               Live.events_since("live-1", %{"cursor" => "start", "limit" => 5}, %{
                 "reader" => "a"
               })

      assert hint ==
               ~s|Insider.Live.events_since("live-1", 0, %{"limit" => 5, "reader" => "a"})|
    end

    test "is refused before the owner is asked, so no session is needed" do
      assert {:error, %{"code" => "invalid_cursor", "hint" => _hint}} =
               Live.events_since("no-such-session", %{"cursor" => 0})
    end

    test "in the session id's or trace id's place is invalid_options naming the argument" do
      assert {:error, error} = Live.digest(%{"session_id" => "live-2", "since" => "mark"})

      assert %{
               "code" => "invalid_options",
               "field" => "session_id",
               "signature" => "digest(session_id, options)",
               "hint" => ~s|Insider.Live.digest("live-2", %{"since" => "mark"})|
             } = error

      assert {:error, error} = Live.trace("live-2", %{"trace_id" => "abc", "human" => true})

      assert %{
               "field" => "trace_id",
               "signature" => "trace(session_id, trace_id, options)",
               "hint" => ~s|Insider.Live.trace("live-2", "abc", %{"human" => true})|
             } = error

      assert {:error, %{"hint" => ~s|Insider.Live.mark("SESSION_ID", %{"label" => "x"})|}} =
               Live.mark(%{"label" => "x"}, %{})
    end

    test "through Insider.Live.JSON, the hint names Insider.Live.JSON" do
      assert %{"error" => error} =
               json(Live.JSON.events_since("live-1", %{"cursor" => 4, "limit" => 100}))

      assert error["code"] == "invalid_cursor"
      assert error["hint"] == ~s|Insider.Live.JSON.events_since("live-1", 4, %{"limit" => 100})|
    end

    test "the positional form still reads" do
      assert {:ok, %{"session_id" => id}} = Live.start(@logger)
      assert {:ok, %{"events" => _events}} = Live.events_since(id, 0, %{"limit" => 100})
    end
  end

  describe "an enum-like option's invalid_options lists what it accepts" do
    test "digest's since lists every window form the parser takes" do
      assert {:error, error} = Live.digest("live-1", %{"since" => "start", "human" => true})
      assert %{"code" => "invalid_options", "field" => "since", "accepted" => accepted} = error

      assert [
               "latest-DURATION: " <> _,
               "latest-N: " <> _,
               "an integer of at least 0: " <> _,
               "mark: " <> _,
               "mark:LABEL: " <> _
             ] = accepted

      assert Enum.at(accepted, 2) =~ "0 being the session start"

      # A timeline takes only the cursor and the marks.
      assert {:error, %{"field" => "since", "accepted" => timeline}} =
               Live.timeline("live-1", %{"pid" => "<0.1.0>", "since" => "latest-5"})

      assert timeline == Enum.drop(accepted, 2)
    end

    test "fixed value sets and unknown options name what is accepted" do
      assert {:error, %{"field" => "disclosure", "accepted" => ["rich", "strict"]}} =
               Live.start(%{"disclosure" => "loose"})

      assert {:error, %{"field" => "components", "accepted" => components}} =
               Live.start(%{"components" => ["log"]})

      assert components == Live.capabilities()["components"]

      assert {:error, %{"field" => "logger_level", "accepted" => levels}} =
               Live.start(%{"logger_level" => "loud"})

      assert "warning" in levels

      assert {:error, %{"field" => "category", "accepted" => categories}} =
               Live.report(%{"category" => "idea", "message" => "m"})

      assert "doc_mismatch" in categories

      assert {:error, %{"field" => "cursor", "accepted" => options}} =
               Live.digest("live-1", %{"cursor" => 4})

      assert "since" in options and options == Enum.sort(options)
    end
  end

  describe "the commands a result suggests" do
    test "are Elixir calls in the node and observer command lines through the observer" do
      assert {:ok, %{"session_id" => id}} = Live.start(@logger)

      assert {:ok, %{"next" => next}} = Live.mark(id, %{"label" => "before", "reader" => "a"})
      assert next == ~s|Insider.Live.digest("#{id}", %{"human" => true, "since" => "mark"})|

      # The call it names runs as written.
      assert {{:ok, %{"window" => %{"since" => "mark"}}}, _binding} = Code.eval_string(next)

      assert %{"ok" => %{"next" => json_next}} = json(Live.JSON.mark(id, %{"label" => "again"}))

      assert json_next ==
               ~s|Insider.Live.JSON.digest("#{id}", %{"human" => true, "since" => "mark"})|

      assert {:ok, %{"next" => observed}} = Observed.call(:mark, [id, %{"label" => "third"}])

      assert observed ==
               "mix insider.live digest \"${N[@]}\" --session #{id} --since-mark --human"

      # The observer's form lasts for its call only.
      assert {:ok, %{"next" => ^next}} = Live.mark(id, %{"label" => "fourth"})
    end

    test "a handoff's resume commands follow the caller" do
      assert {:ok, %{"session_id" => id}} = Live.start(@logger)
      assert {:ok, _batch} = Live.events_since(id, 0, %{"reader" => "agent-a"})

      assert {:ok, %{"resume" => resume}} = Live.handoff_record(id)

      assert resume["observer"] == [
               ~s|Insider.Live.events_since("#{id}", 0, %{"reader" => "agent-a"})|
             ]

      assert resume["join"] ==
               ~s|Insider.Live.events_since("#{id}", "latest", %{"reader" => "NAME"})|

      assert {:ok, %{"resume" => resume}} = Observed.call(:handoff_record, [id])

      assert resume["observer"] == [
               "mix insider.live events \"${N[@]}\" --session #{id} --cursor 0 --reader agent-a"
             ]

      assert resume["join"] ==
               "mix insider.live events \"${N[@]}\" --session #{id} --cursor latest --reader NAME"
    end
  end

  # The owner forgets a stopped session shortly after the stop returns.
  defp assert_eventually(predicate, attempts \\ 100)

  defp assert_eventually(predicate, attempts) when attempts > 0 do
    if predicate.() do
      :ok
    else
      Process.sleep(20)
      assert_eventually(predicate, attempts - 1)
    end
  end

  defp assert_eventually(_predicate, 0), do: flunk("expected state was not reached")
end
