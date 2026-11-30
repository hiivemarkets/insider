defmodule Insider.Live.Usage do
  @moduledoc false

  # An options map given where a positional argument goes. A cold caller
  # writes `events_since(id, %{"cursor" => 4, "limit" => 100})`, and the map
  # lands in the cursor's place; or `digest(%{"session_id" => id, …})`, and
  # it lands in the session id's. Such a call is refused before anything
  # runs, with an error that says which argument got the map, names the
  # signature, and gives the corrected call (`"hint"`) built from the map:
  # the values it holds under a positional argument's name go in their
  # places, a placeholder for any it lacks, and the rest go in the options.
  # The map form is never accepted as a second calling convention.
  #
  # A map in the cursor's place is `invalid_cursor`; in any other place it
  # is `invalid_options`, with `"field"` naming the argument.

  alias Insider.Live.Command
  alias Insider.Live.Error
  alias Insider.Live.Options
  alias Insider.Redaction.Credentials

  # Each checked function's positional arguments before its options, with
  # the placeholder a hint writes when the map does not hold the value.
  @session [{"session_id", "SESSION_ID"}]
  @positional %{
    events_since: @session ++ [{"cursor", 0}],
    trace: @session ++ [{"trace_id", "TRACE_ID"}],
    digest: @session,
    trends: @session,
    mark: @session,
    marks: @session,
    timeline: @session,
    mutations: @session,
    changes: @session,
    baseline: @session,
    stop: @session,
    amend: @session
  }

  @doc """
  `nil` when no positional argument of `function` holds an options map,
  else the error that refuses the call. `arguments` are the call's
  arguments, its options last.
  """
  @spec misplaced(atom(), list()) :: map() | nil
  def misplaced(function, arguments) do
    positional = Map.fetch!(@positional, function)
    {given, [options]} = Enum.split(arguments, length(positional))
    pairs = Enum.zip(positional, given)

    case Enum.find(pairs, fn {_parameter, value} -> options?(value) end) do
      nil -> nil
      {{name, _placeholder}, _value} -> error(function, name, pairs, options)
    end
  end

  defp error(function, name, pairs, options) do
    pool =
      for {_parameter, value} <- pairs, options?(value), reduce: %{} do
        pool -> Map.merge(pool, stringify(value))
      end

    values = Enum.map(pairs, fn {parameter, value} -> value(parameter, value, pool) end)
    names = Enum.map(pairs, fn {{parameter, _placeholder}, _value} -> parameter end)
    rest = Map.drop(pool, ["session" | names])
    options = if options?(options), do: Map.merge(rest, stringify(options)), else: rest
    signature = "#{function}(#{Enum.join(names ++ ["options"], ", ")})"

    # The receipt keys every invalid_cursor carries are nil: no session was
    # read.
    {code, details} =
      if name == "cursor",
        do: {"invalid_cursor", %{"oldest_receipt" => nil, "next_receipt" => nil}},
        else: {"invalid_options", %{"field" => name}}

    # The hint echoes the caller's values, so credentials are masked in it
    # as in every other result.
    {arguments, _masks} = Credentials.mask(values ++ [options])

    code
    |> Error.new(
      Map.merge(details, %{
        "signature" => signature,
        "hint" => Command.call(function, arguments)
      })
    )
    |> Map.put(
      "message",
      "the #{name} argument is an options map; the signature is #{signature}, " <>
        "so the options map goes last. hint is the corrected call"
    )
  end

  # A positional argument given as itself is kept; one taken from the map
  # is used only when it is valid there, else the placeholder.
  defp value({name, placeholder}, given, pool) do
    if options?(given) do
      found = Map.get(pool, name, if(name == "session_id", do: pool["session"]))
      if valid?(name, found), do: found, else: placeholder
    else
      given
    end
  end

  defp valid?("cursor", cursor),
    do: Options.cursor(cursor) != :error or match?({:mark, _label}, Options.mark_cursor(cursor))

  defp valid?(_name, value), do: is_binary(value)

  defp options?(value) when is_map(value), do: not is_struct(value)
  defp options?([_ | _] = value), do: Keyword.keyword?(value)
  defp options?(_value), do: false

  defp stringify(options) do
    Map.new(options, fn
      {key, value} when is_atom(key) -> {Atom.to_string(key), value}
      {key, value} -> {key, value}
    end)
  end
end
