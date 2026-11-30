# Suggested commands follow the caller, and the observer marks its calls

## Context

The commands a live result suggests are a mark's `next`, a handoff's
`resume`, each hint's and anomaly's `command`, the `Next:` and `next:` lines
of a human `text`, and the baseline's clear command. The 2026-11-18 decision
([Observer output names the command it was run with](2026-11-18_observer_output_names_the_command_it_was_run_with.md))
kept the core writing them in the Mix task's form for every caller,
`mix insider.live digest "${N[@]}" --session live-1 --since-mark --human`,
and let the observer rewrite them to the form it was run with. It reasoned
that the core cannot know its caller.

An agent that calls `Insider.Live` in the node, through Tidewave
`project_eval` or a remote shell, was then told to run a Mix task the host
app does not have. Its next step is an Elixir call in the node, and nothing
in the result named it.

## Decision

- The Lab observer calls every operation that returns a result through
  `Insider.Live.Observed.call(function, arguments)`, in place of
  `Insider.Live.function(arguments…)`. It runs the same function with the
  same arguments and returns the same result, except that the suggested
  commands are observer command lines in the Mix task's form. The observer
  rewrites them to the form it was run with, exactly as before.
  `Observed` has one clause per operation the observer calls, so nothing
  else can be reached through it, and it uses no `apply`.
- Any other caller gets the Elixir call to run in the node, through the
  module it called:
  `Insider.Live.digest("live-1", %{"human" => true, "since" => "mark"})`,
  or `Insider.Live.JSON.digest(…)` when it called `Insider.Live.JSON`.
  Arguments are written as Elixir source with `inspect`, so a value such as
  a label is quoted and escaped and the call parses as written.
- The form is held in the calling process's dictionary for the length of
  one call (`Insider.Live.Command.within/2`). Every suggested command is
  built in the calling process, except the hints of an `events_since`
  batch, which the owner builds. The owner builds those as observer command
  lines, and `events_since` converts them for a caller in the node into the
  `Insider.Live.amend/2` call with the hint's `"options"`, which every hint
  that has a command carries and which are the same change.
- A handoff's `resume` keeps its keys, `observer` and `join`; their values
  follow the caller like every other suggested command.
- The welcome document is unchanged in form: it is the observer's
  reference, and its hash does not depend on the caller. Its Tidewave
  transport gains `calls`, a sentence that says arguments are positional
  and suggested commands are in-node calls when called in the node.

## Why

The commands are instructions to whoever called, so they belong in that
caller's form. Only the observer runs a command line, and only the observer
can say that it did, so the observer marks its calls and every other caller
gets the default. Marking the call with a separate entry point, rather than
an option, needs no new key in any options map, and so no options
validation changes.

Building the forms where each command is built keeps both exact: the
observer's command lines are the ones its tests run through a shell, and
the Elixir calls carry the same values. The one place the caller does not
build them, the owner's batch hints, carries the exact options map beside
each command already, so converting there loses nothing.

## Consequences

- A test pins each form for a mark's `next`, a handoff's `resume`, the
  digest's and a batch's hints and `Next:` lines, the anomalies' commands
  and `next:` lines, and the baseline's clear command: an Elixir call when
  called in the node, through `Insider.Live.JSON` when called there, and the
  observer's command line through `Observed`. Both the Mix task's and the
  escript's output keep their command lines.
- An observer and a target of different Insider versions do not talk: the
  observer refuses the target with `insider_version_mismatch` before any
  operation, unless `--force-load` replaces the target's Insider with its
  own. So a 0.1.5 observer never calls a 0.1.4 node's missing
  `Observed`, and a 0.1.4 observer never reads a 0.1.5 node's Elixir calls.
- An in-node subscriber's pushed batches carry no hints, so they need no
  form.
- A new suggested command must be built with `Insider.Live.Command.pick/3`
  (or come from a hint's options), and a new operation the observer calls
  needs its clause in `Observed`.
- This supersedes the 2026-11-18 decision's point that the core writes the
  Mix task's form for every caller. Its rewriting in the observer stands.
