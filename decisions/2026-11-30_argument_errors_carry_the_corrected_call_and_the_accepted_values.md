# Argument errors carry the corrected call and the accepted values

## Context

`Insider.Live` takes positional arguments with the options map last:
`events_since(session_id, cursor, options)`. Agents calling it in the node
wrote `events_since(id, %{"cursor" => 4, "limit" => 100})`. The map became
the cursor, and the error was the generic `invalid_cursor` ("the cursor is
not an integer of at least 0 or \"latest\" …"), which never said the map
landed in the cursor's place. A digest with `"since" => "start"` was
`invalid_options` with `field` `since` and no word of what `since` takes.

## Decision

- An options map, or a keyword list, given in a positional argument's
  place is refused before anything runs, for `events_since/3`, `trace/3`,
  and every operation that takes a session id and options (`digest`,
  `trends`, `mark`, `marks`, `timeline`, `mutations`, `changes`, `baseline`,
  `stop`, `amend`). In the cursor's place it is `invalid_cursor`; in the
  session id's or trace id's place it is `invalid_options` with `field`
  naming the argument. The error gains two keys (three with `hint_note`):
  - `signature`, such as `events_since(session_id, cursor, options)`;
  - `hint`, the corrected call, built from the map: the values it holds
    under a positional argument's name (`cursor`, `session_id` or
    `session`, `trace_id`) go in their places when valid there, a
    placeholder (`0`, `"SESSION_ID"`, `"TRACE_ID"`) otherwise, and the rest
    go in the options map, merged with any options given. It names the
    module that was called, `Insider.Live` or `Insider.Live.JSON`.
  Its `message` names the argument and the signature, in place of the
  code's general message. The hint echoes the caller's values, so it is
  credential-masked like every other result. It repeats only plain data
  (string-keyed maps, keyword lists made maps, lists, strings, numbers,
  booleans, nil); any other term shows as `"[UNRENDERABLE]"`, so nothing
  inside a struct or tuple is echoed. The walk reads at most 128 entries,
  4 levels and 1,024 bytes per string, and the hint at most 4,096 bytes;
  past any bound it is the generic call (the given session id or cursor
  when short, placeholders otherwise, and `%{}`) with `hint_note` saying
  why. An `invalid_cursor` refused
  here keeps the code's `oldest_receipt` and `next_receipt` keys, `nil`,
  since no session was read.
- The map form is never accepted as a second calling convention.
- An `invalid_options` error for an option that takes a fixed set of
  values or forms gains `accepted`, a list of strings: a window's `since`
  (each form the parser takes, with its meaning; a timeline's only the
  integer and mark forms), `disclosure`, `components`, `logger_level`,
  `calls_results`, and a report's `category`. An unknown option's error
  lists the options the operation takes in `accepted`.
- Both are additive keys of `insider.live-error/v1`; no code, key or
  existing value changes, and the schema keeps its version.

## Why

An agent fixes a call from its error. The general message described a
cursor that was malformed, not a map that was misplaced, so the agent
guessed. Naming the signature and giving the call to run turns the error
into the fix. Accepting the map form instead would make two calling
conventions to document, test and keep consistent, for a mistake that one
error now corrects.

`accepted` lists what the parser takes, read from the same attributes the
parser matches, so it cannot drift from it. Strings with their meanings
serve a pattern (`latest-N`) as well as a literal (`rich`).

## Consequences

- A test pins the error for each misplaced argument, the hint built from a
  map, a keyword list and given options, the `Insider.Live.JSON` form, and
  `accepted` for each listed option.
- The observer never sends a map in a positional place, so its output is
  unchanged. Its own `expected` and `option` keys stay as they were;
  `accepted` comes from the target.
- A new enum-like option should name its values in `accepted` when it is
  refused; a new operation with positional arguments should be added to
  `Insider.Live.Usage`.
