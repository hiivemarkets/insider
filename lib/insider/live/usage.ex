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

  # What a hint may repeat of the caller's values: entries in all, nesting,
  # one string's bytes, and the rendered call's bytes. Past any of them the
  # hint is the generic call with `"hint_note"`.
  @entries_max 128
  @depth_max 4
  @text_max_bytes 1_024
  @hint_max_bytes 4_096
  # What a hint shows in place of a term it cannot show as plain data.
  @unrenderable "[UNRENDERABLE]"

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
    names = Enum.map(pairs, fn {{parameter, _placeholder}, _value} -> parameter end)
    signature = "#{function}(#{Enum.join(names ++ ["options"], ", ")})"

    # The receipt keys every invalid_cursor carries are nil: no session was
    # read.
    {code, details} =
      if name == "cursor",
        do: {"invalid_cursor", %{"oldest_receipt" => nil, "next_receipt" => nil}},
        else: {"invalid_options", %{"field" => name}}

    code
    |> Error.new(
      Map.merge(details, Map.put(hint(function, pairs, options), "signature", signature))
    )
    |> Map.put(
      "message",
      "the #{name} argument is an options map; the signature is #{signature}, " <>
        "so the options map goes last. hint is the corrected call"
    )
  end

  # The corrected call, built from the caller's values once they are plain
  # (`plain/3`) and credential-masked; a call too large to repeat, or one
  # whose values are past the bounds, is the generic call with a note.
  defp hint(function, pairs, options) do
    with {:ok, call} <- corrected(function, pairs, options),
         true <- byte_size(call) <= @hint_max_bytes do
      %{"hint" => call}
    else
      _too_large ->
        values = Enum.map(pairs, &generic/1)

        %{
          "hint" => Command.call(function, values ++ [%{}]),
          "hint_note" =>
            "the options map is too large or too deeply nested to repeat here; " <>
              "give the positional arguments in their places and the options map last"
        }
    end
  end

  # A generic hint keeps a short string or integer given in its own place
  # (masked), and a placeholder for anything else.
  defp generic({{name, placeholder}, given}) do
    cond do
      is_binary(given) and byte_size(given) <= 64 and String.printable?(given) ->
        Credentials.mask_text(given)

      name == "cursor" and is_integer(given) and given >= 0 ->
        given

      true ->
        placeholder
    end
  end

  defp corrected(function, pairs, options) do
    raw = Enum.map(pairs, fn {_parameter, value} -> value end)

    with {:ok, given, _budget} <- plain_list(raw ++ [options], @entries_max) do
      {given, [options_given]} = Enum.split(given, length(raw))
      plain = Enum.zip(pairs, given)

      pool =
        for {{_parameter, value}, plain} <- plain, options?(value), reduce: %{} do
          pool -> Map.merge(pool, plain)
        end

      values =
        Enum.map(plain, fn {{parameter, value}, plain} -> value(parameter, value, plain, pool) end)

      names = Enum.map(pairs, fn {{parameter, _placeholder}, _value} -> parameter end)
      rest = Map.drop(pool, ["session" | names])
      options = if options?(options), do: Map.merge(rest, options_given), else: rest

      # The hint echoes the caller's values, so credentials are masked in it
      # as in every other result.
      {arguments, _masks} = Credentials.mask(values ++ [options])
      {:ok, Command.call(function, arguments)}
    end
  end

  # The caller's value as a plain term a hint can show: string-keyed maps
  # (a keyword list becomes one), lists, strings, numbers, booleans and nil.
  # Anything else (a struct, tuple, pid, function, reference or port) is
  # `@unrenderable`, so nothing it holds is echoed. The walk stops, with
  # `:too_large`, past `budget` entries in all, `@depth_max` levels, or a
  # string of more than `@text_max_bytes`, so it never reads a large value.
  defp plain(_value, depth, _budget) when depth > @depth_max, do: :too_large
  defp plain(_value, _depth, budget) when budget <= 0, do: :too_large

  defp plain(value, _depth, budget) when is_binary(value) do
    cond do
      byte_size(value) > @text_max_bytes -> :too_large
      String.valid?(value) -> {:ok, value, budget - 1}
      true -> {:ok, @unrenderable, budget - 1}
    end
  end

  defp plain(value, _depth, budget) when is_number(value) or is_boolean(value) or is_nil(value),
    do: {:ok, value, budget - 1}

  defp plain(value, depth, budget) when is_atom(value),
    do: plain(Atom.to_string(value), depth, budget)

  defp plain(value, depth, budget) when is_map(value) and not is_struct(value) do
    if map_size(value) > budget,
      do: :too_large,
      else: plain_pairs(Map.to_list(value), depth, budget - 1)
  end

  defp plain([{key, _value} | _rest] = list, depth, budget) when is_atom(key) do
    with {:ok, items} <- bounded(list, budget, []) do
      if Enum.all?(items, &match?({key, _value} when is_atom(key), &1)),
        do: plain_pairs(items, depth, budget - 1),
        else: plain_items(items, depth, budget)
    end
  end

  defp plain(value, depth, budget) when is_list(value) do
    with {:ok, items} <- bounded(value, budget, []), do: plain_items(items, depth, budget)
  end

  defp plain(_value, _depth, budget), do: {:ok, @unrenderable, budget - 1}

  # A map's or keyword list's entries as a string-keyed map.
  defp plain_pairs(pairs, depth, budget) do
    Enum.reduce_while(pairs, {:ok, %{}, budget}, fn {key, value}, {:ok, map, budget} ->
      with {:ok, key, budget} <- plain_key(key, budget),
           {:ok, value, budget} <- plain(value, depth + 1, budget) do
        {:cont, {:ok, Map.put(map, key, value), budget}}
      else
        :too_large -> {:halt, :too_large}
      end
    end)
  end

  defp plain_key(key, budget) when is_atom(key), do: plain_key(Atom.to_string(key), budget)

  defp plain_key(key, budget) when is_binary(key), do: plain(key, 0, budget)

  defp plain_key(_key, budget), do: {:ok, @unrenderable, budget}

  defp plain_items(items, depth, budget) do
    Enum.reduce_while(items, {:ok, [], budget}, fn item, {:ok, list, budget} ->
      case plain(item, depth + 1, budget) do
        {:ok, item, budget} -> {:cont, {:ok, [item | list], budget}}
        :too_large -> {:halt, :too_large}
      end
    end)
    |> case do
      {:ok, list, budget} -> {:ok, Enum.reverse(list), budget}
      :too_large -> :too_large
    end
  end

  # The arguments as plain terms, in order, sharing one budget.
  defp plain_list(values, budget), do: plain_items(values, -1, budget)

  # At most `budget` items of a proper list; a longer or improper one is
  # `:too_large`, read no further than that.
  defp bounded([item | rest], budget, acc) when budget > 0,
    do: bounded(rest, budget - 1, [item | acc])

  defp bounded([], _budget, acc), do: {:ok, Enum.reverse(acc)}
  defp bounded(_rest, _budget, _acc), do: :too_large

  # A positional argument given as itself is kept (as its plain form); one
  # taken from the map is used only when it is valid there, else the
  # placeholder.
  defp value({name, placeholder}, given, plain, pool) do
    if options?(given) do
      found = Map.get(pool, name, if(name == "session_id", do: pool["session"]))
      if valid?(name, found), do: found, else: placeholder
    else
      plain
    end
  end

  defp valid?("cursor", cursor),
    do: Options.cursor(cursor) != :error or match?({:mark, _label}, Options.mark_cursor(cursor))

  defp valid?(_name, value), do: is_binary(value)

  defp options?(value) when is_map(value), do: not is_struct(value)
  # Only the first entry is looked at, so a long list is never walked here.
  defp options?([{key, _value} | _rest]) when is_atom(key), do: true
  defp options?(_value), do: false
end
