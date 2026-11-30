defmodule Insider.Live.SlotWorkerTest do
  use ExUnit.Case, async: true

  alias Insider.Live.SlotWorker

  defp options(slots, overrides \\ []) do
    Keyword.merge(
      [slots: slots, heap_words: 1_000_000, include_shared_binaries: false, await_ms: 1_000],
      overrides
    )
  end

  defp slots, do: [:"slot_worker_test_#{System.unique_integer([:positive])}"]

  test "returns the work's result and leaves nothing registered" do
    [slot] = slots = slots()
    assert {:ok, :done} = SlotWorker.run(fn -> {:ok, :done} end, options(slots))
    assert Process.whereis(slot) == nil
  end

  test "a caller is busy while every slot is held" do
    [slot] = slots = slots()
    test = self()

    holder =
      spawn(fn ->
        SlotWorker.run(
          fn ->
            send(test, {:holding, self()})
            receive do: (:release -> :ok)
          end,
          options(slots, await_ms: 5_000)
        )
      end)

    assert_receive {:holding, worker}, 1_000
    assert Process.whereis(slot) == worker
    assert {:error, %{"code" => "busy"}} = SlotWorker.run(fn -> :never end, options(slots))
    send(worker, :release)
    ref = Process.monitor(holder)
    assert_receive {:DOWN, ^ref, :process, ^holder, _reason}, 1_000
  end

  test "a worker that exits is unavailable" do
    assert {:error, %{"code" => "unavailable"}} =
             SlotWorker.run(fn -> exit(:boom) end, options(slots()))
  end

  test "a worker over its heap limit is killed and unavailable" do
    assert {:error, %{"code" => "unavailable"}} =
             SlotWorker.run(
               fn -> Enum.to_list(1..1_000_000) end,
               options(slots(), heap_words: 10_000)
             )
  end

  test "a late worker is killed and the call is a timeout" do
    [slot] = slots = slots()
    test = self()

    assert {:error, %{"code" => "timeout"}} =
             SlotWorker.run(
               fn ->
                 send(test, {:worker, self()})
                 Process.sleep(:infinity)
               end,
               options(slots, await_ms: 50)
             )

    # The killed worker has exited, and given its slot back, by the time
    # the call returns.
    assert_received {:worker, worker}
    refute Process.alive?(worker)
    assert Process.whereis(slot) == nil
  end

  # The wait for a worker's exit is bounded by the call's own deadline: a
  # worker that has replied but not exited by then is killed, and the call
  # returns its result once the worker is gone. The bound here is far past
  # the 50 ms deadline plus the kill grace; an unbounded wait never returns.
  test "a worker that outlives its reply is killed at the deadline and its result returned" do
    [slot] = slots = slots()
    test = self()

    hold = fn ->
      send(test, {:replied, self()})
      receive do: (:never -> :ok)
    end

    call =
      Task.async(fn ->
        SlotWorker.run(fn -> {:ok, :done} end, options(slots, await_ms: 50, after_reply: hold))
      end)

    assert_receive {:replied, worker}, 1_000
    assert {:ok, {:ok, :done}} = Task.yield(call, 5_000) || Task.shutdown(call, :brutal_kill)
    refute Process.alive?(worker)
    assert Process.whereis(slot) == nil
  end

  # A worker holds its slot until it exits, and it exits after it replies.
  # A call that returned at the reply let the caller's next call find the
  # slot still held and answer `busy` with nothing running.
  test "back-to-back calls on one slot are never busy" do
    slots = slots()

    for index <- 1..200 do
      assert {:ok, ^index} = SlotWorker.run(fn -> {:ok, index} end, options(slots))
    end
  end
end
