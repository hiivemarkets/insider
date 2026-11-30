defmodule Insider.Live.Command do
  @moduledoc false

  # The commands a result suggests (a mark's `next`, a handoff's `resume`,
  # each hint's and anomaly's `command`, the `Next:` and `next:` lines of a
  # human text, and the baseline's clear command) are written in the form of
  # whoever called:
  #
  # - the Lab observer calls through `Insider.Live.Observed.call/2`, and gets
  #   observer command lines in the Mix task's form (`mix insider.live …`),
  #   which the observer rewrites to the form it was run with;
  # - any other caller (Tidewave `project_eval`, IEx, application code) gets
  #   the Elixir call to run in the node, through the module it called:
  #   `Insider.Live.digest("live-1", %{"since" => "mark"})`, or
  #   `Insider.Live.JSON.digest(…)` when it called `Insider.Live.JSON`.
  #
  # The form is held in the calling process's dictionary for the length of
  # one call (`within/2`). Every command is built in the calling process,
  # except the hints of an `events_since` batch: the owner builds those as
  # observer command lines, and the caller converts them
  # (`Insider.Live.Hints.in_form/2`).

  @key {__MODULE__, :form}
  @inspect [
    limit: :infinity,
    printable_limit: :infinity,
    charlists: :as_lists,
    custom_options: [sort_maps: true]
  ]

  @typedoc "`:observer`, or the module whose Elixir calls a command names."
  @type form :: :observer | module()

  @doc "Runs `fun` with the commands it builds in `form`."
  @spec within(form(), (-> result)) :: result when result: term()
  def within(form, fun) when is_atom(form) do
    previous = Process.put(@key, form)

    try do
      fun.()
    after
      if previous, do: Process.put(@key, previous), else: Process.delete(@key)
    end
  end

  @doc "Whether the Lab observer made the current call."
  @spec observer?() :: boolean()
  def observer?, do: Process.get(@key) == :observer

  @doc """
  `command`, an observer command line, when the observer called; otherwise
  the Elixir call of `function` with `arguments` (`call/2`).
  """
  @spec pick(String.t(), atom(), list()) :: String.t()
  def pick(command, function, arguments),
    do: if(observer?(), do: command, else: call(function, arguments))

  @doc """
  The Elixir call of `function` with `arguments`, through the module that
  was called (`Insider.Live` unless `Insider.Live.JSON` was), each argument
  written as Elixir source.
  """
  @spec call(atom(), list()) :: String.t()
  def call(function, arguments) do
    module =
      case Process.get(@key) do
        module when is_atom(module) and module not in [nil, :observer] -> module
        _direct -> Insider.Live
      end

    "#{inspect(module)}.#{function}(#{Enum.map_join(arguments, ", ", &inspect(&1, @inspect))})"
  end
end
