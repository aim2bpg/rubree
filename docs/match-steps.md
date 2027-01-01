# Match steps

**Match steps** replays a match under the railroad diagram, one step at a time, in the spirit of
regex101's debugger. Like the rest of Rubree it runs fully in the browser, on Ruby in WebAssembly.

## How it works

```
input (pattern, test string, options)
  └ the result frame is rendered again (Turbo Frame, as for every other result)
      └ RegularExpression#match_trace
          └ RegularExpression::MatchTrace          app/models/regular_expression/match_trace.rb
              ├ parses the pattern with regexp_parser (the tree the diagram is drawn from)
              ├ turns the tree into small nodes that know where they sit in the pattern
              └ runs a backtracking matcher over them and records every step
      └ _match_steps.html.erb puts the steps in a data attribute as JSON
          └ match_steps_controller.js (Stimulus) replays them
```

### The trace

A step is `[attempt, pos, ts, te, kind, node, note]`:

| Field      | Meaning                                                                    |
| ---------- | -------------------------------------------------------------------------- |
| `attempt`  | where in the string this attempt began (for `done`, where the match began) |
| `pos`      | the position in the string after the step (for a failure, where it failed) |
| `ts`, `te` | where the step's part of the pattern starts and ends                       |
| `kind`     | `try`, `ok`, `fail`, `back`, or `done` (a match ends)                      |
| `node`     | what kind of part it is (`lit`, `set`, `quant`, `alt`, `group`, …)         |
| `note`     | which branch or repeat, such as `repeat:2`                                 |

The matcher decides single characters (a literal, a set, `\d`, `\p{..}`, with `i`, `m` and `x`) by
building a `Regexp` for that one piece and asking Ruby, so that the fine rules are Ruby's own.
Everything else (sequences, alternation, repeats, groups, backreferences, anchors, lookahead,
atomic groups and possessive repeats) is walked by the matcher itself.

Matches are found the way `String#scan` finds them: the next search starts where the last match
ended, or one character on after an empty match. The failed tries after the last match are kept: they
are how the engine learns there is no other one. The replay ends with a step of its own (`Done` with
the number of matches, `No match`, or `Stopped`), which the UI adds after the trace.

### The diagram

`RailroadDiagramBuilder` tags every box with `data-ts` and `data-te`, the span of the pattern it
draws. The step's span picks the smallest box that holds it. The frame is one element that glides
from box to box; the boxes a character was taken with are tinted until it is given back.

The frame is not drawn until the replay is used (a button, the slider, an arrow key or play), and
not again after the pattern is changed, so the diagram can be read as a diagram. The replay is only
noticed from its controls below the diagram.

### Limits

- **Unsupported syntax** is not approximated: lookbehind, `\G`, `\K`, `\R`, `\X`, conditionals,
  absence operators, subexpression calls and relative backreferences show a note instead. So does
  `/i` on text where Ruby folds one character into several (`ß` as `ss`), which a character at a
  time cannot judge
- At most **2000 steps** and **400 characters** of test string; beyond that the replay is cut
  short and says so
- A match that Ruby stopped for taking too long (`Regexp.timeout`) is not traced
- The replay is checked against `Regexp` (matches and captures, with the `i`, `m` and `x` options).
  It differs in rare cases, around captures set inside an empty loop

### Pacing

Each kind of step has its own length. A long trace is sped up so that it plays through in about
40 seconds at 1×. Slowing it down (0.5×) is not squeezed by that. `prefers-reduced-motion` is
respected.
