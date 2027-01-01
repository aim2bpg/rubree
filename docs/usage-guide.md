# Rubree Usage Guide

A feature-by-feature walkthrough of the Rubree regular expression editor. Every section has the
same parts: an animation, what the feature does, something to try and what you should see.

**Live demo:** [aim2bpg.github.io/rubree](https://aim2bpg.github.io/rubree/)

In the animations, red marks what to click, blue what to type and amber what to read.

---

## Table of Contents

1. [Getting Started](#1-getting-started)
2. [Matching](#2-matching)
3. [Display and Escape Sequences](#3-display-and-escape-sequences)
4. [Capture Groups](#4-capture-groups)
5. [Named Captures](#5-named-captures)
6. [Options](#6-options)
7. [Railroad Diagram](#7-railroad-diagram)
8. [Substitution](#8-substitution)
9. [Ruby Code](#9-ruby-code)
10. [Examples](#10-examples)
11. [ReDoS Check](#11-redos-check)
12. [Permalink](#12-permalink)
13. [Language](#13-language)
14. [Quick Reference](#14-quick-reference)

---

## 1. Getting Started

![Boot flow](screenshots/features/gif_boot.gif)

Rubree runs Ruby in your browser with WebAssembly, so the first visit loads the runtime.

**Try it:**

1. Click **Get started**
2. Read the terms of service and click **Agree and Start / 同意して開始**
3. Wait about 10 seconds

**Expected:** a progress bar, then the editor. Later visits use the Service Worker cache and
start much faster. Rubree supports Chrome and Edge.

---

## 2. Matching

![Matching](screenshots/features/gif_match.gif)

Matches are highlighted as you type, like Ruby's `scan`: every match, not only the first.

**Try it:**

- Pattern: `(hello|world)`
- Test string: `hello world foo bar`

**Expected:**

- `hello` and `world` are highlighted in **Match result**
- The time of one match is shown, as an average of 5 runs
- **Match groups** lists the groups of each match

**Slow patterns:** a warning appears when a match takes 100 ms or more. A match that runs for
more than 1 second is stopped, and Rubree says so instead of showing a result.

---

## 3. Display and Escape Sequences

![Display options](screenshots/features/gif_display.gif)

| Checkbox             | Where                  | What it does                                                    |
| -------------------- | ---------------------- | --------------------------------------------------------------- |
| **Wrap words**       | Match result           | Wraps long lines, or scrolls them sideways                      |
| **Show invisibles**  | Match result           | Shows tabs and newlines as `⇥`, `⏎` and `␍`                     |
| **Interpret \n, \t** | Heading of test string | Reads escape sequences in the test string. It is off by default |

The test string is used as you type it: `\t` is a backslash and the letter `t`. **Interpret \n,
\t** appears once the test string holds such a sequence, and stays while it is checked. The browser
remembers your choice. A permalink or an example sets the box for its own content without
changing what is remembered.

**Try it:**

- Pattern: `\s`
- Test string: `a\tb`, then check **Interpret \n, \t**

**Expected:** no match before the checkbox is on, and a tab that matches after.

---

## 4. Capture Groups

![Capture groups](screenshots/features/gif_captures.gif)

**Match groups** lists the numbered groups of every match.

**Try it:**

- Pattern: `(\d{4})-(\d{2})-(\d{2})`
- Test string: `Today is 2026-06-07, tomorrow is 2026-06-08`

**Expected:**

- Both dates are highlighted
- **Match 1** shows `2026`, `06`, `07` and **Match 2** shows `2026`, `06`, `08`

A group that matched empty text is shown as `""`, and a group that did not take part as `nil`.

---

## 5. Named Captures

![Named captures](screenshots/features/gif_named_captures.gif)

Groups written as `(?<name>...)` are listed by name, and the diagram shows the names.

**Try it:**

- Pattern: `(?<year>\d{4})-(?<month>\d{2})-(?<day>\d{2})`
- Test string: `Today is 2026-06-07`

**Expected:** `year 2026`, `month 06`, `day 07`.

---

## 6. Options

![Options](screenshots/features/gif_options.gif)

The **Options** field above the pattern takes the flags of a Ruby regexp.

| Flag | Meaning                                       |
| ---- | --------------------------------------------- |
| `i`  | Case insensitive                              |
| `m`  | Multiline: `.` also matches a newline         |
| `x`  | Extended: ignores whitespace, allows comments |

**Try it:**

- Pattern: `hello`
- Test string: `Hello World HELLO hello`
- Options: `i`

**Expected:** only `hello` matches without the option; `Hello`, `HELLO` and `hello` with it.

---

## 7. Railroad Diagram

![Railroad diagram](screenshots/features/gif_diagram.gif)

The diagram of the pattern is drawn by
[railroad_diagrams](https://github.com/ydah/railroad_diagrams), a Ruby gem that runs in your
browser.

- The magnifier enlarges the diagram, with `/pattern/options` as its title
- The clip icon next to it copies the diagram as a PNG
- With `i`, the diagram shows every character that matches, including multi-character case
  folding such as `ss` and `ß`

**Try it:**

- Pattern: `ss`
- Options: `i`
- Test string: `ß SS`

**Expected:** both match, and the diagram offers `ß` as an alternative to two `s`.

### Match steps

![Match steps](screenshots/features/gif_match_steps.gif)

Under the diagram, **Match steps** replays how Ruby finds the matches, one step at a time. The
steps come from a backtracking matcher that walks the same parsed pattern as the diagram, so the
frame in the diagram, the highlighted part of the pattern and the marked characters of the test
string always agree. See [Match steps](match-steps.md) for how it works and where it stops.

- The buttons, the slider and the arrow keys move a step at a time; the play button replays at the
  speed chosen in the select beside it (0.5×, 1×, 2× or 4×). The diagram stays bare until a button, the
  slider, a key or play is used
- The frame in the diagram says what the step is: **Try**, **OK**, **Fail**, **Back** (a choice is
  given up because what follows failed) or **Match**, and **Done** when the search is over. On a
  **Back**, a dashed frame shows where the match goes back to
- The boxes the attempt has taken a character with are tinted until it gives them back, so the way
  through the pattern so far stays visible
- The left bar of the diagram lights when an attempt starts, and the right bar when a match ends and
  when the search is done, which marks every match together and counts them
- Every match is replayed, the way `scan` finds them. The ones already found stay marked
- Attempts and backtracks are counted at the end, so a pattern that backtracks a lot shows it

**Try it:**

- Pattern: `(a|ab)c`
- Test string: `abc`

**Expected:** `a` is tried first, then given up when `c` does not follow, and `ab` is tried next.

---

## 8. Substitution

![Substitution](screenshots/features/gif_substitution.gif)

The **Substitution** field previews `gsub`, with the replaced parts highlighted. It takes the
notation of Ruby: `\1`, `\k<name>`, `\0` and so on. `$1` is not expanded.

**Try it:**

- Pattern: `(?<year>\d{4})-(?<month>\d{2})-(?<day>\d{2})`
- Test string: `2026-06-07 and 2025-12-31`
- Substitution: `\k<day>/\k<month>/\k<year>`

**Expected:** `07/06/2026 and 31/12/2025`.

---

## 9. Ruby Code

![Ruby code](screenshots/features/gif_snippet.gif)

**Show** next to **Ruby code** opens a script that reproduces what is on screen. The clip icon
copies it.

**Try it:**

- Pattern: `(?<year>\d{4})-(?<month>\d{2})-(?<day>\d{2})`
- Test string: `2026-06-07`

**Expected:**

```ruby
# Ruby code for testing the regex
pattern = /(?<year>\d{4})-(?<month>\d{2})-(?<day>\d{2})/
test_string = "2026-06-07"

puts "Pattern: #{pattern.inspect}"
puts "Test string: #{test_string}"
puts

# Match and captures
if match = pattern.match(test_string)
  puts "Match result:"
  puts "  Full match: #{match[0]}"
  if match.names.any?
    puts "  Named captures:"
    puts "    year: #{match[:year]}"
    puts "    month: #{match[:month]}"
    puts "    day: #{match[:day]}"
  end
else
  puts "No match."
end
```

With a substitution, the script also prints the result of `gsub`.

---

## 10. Examples

![Examples](screenshots/features/gif_examples.gif)

Three ways to fill the editor:

- **Try this example** loads a date pattern with a substitution
- **🎲** loads a random example
- **Regex Examples** opens a panel: choose a category, then an example

**Expected:** the pattern, test string, options and substitution of the example are filled in.
Examples about tabs or control characters write them as `\t` or `\x01` and check **Interpret
\n, \t**.

---

## 11. ReDoS Check

![ReDoS check](screenshots/features/gif_redos.gif)

The **ReDoS** tab next to the diagram checks the pattern for ReDoS (Regular Expression Denial of
Service). The check runs in your browser with
[recheck](https://makenowjust-labs.github.io/recheck/), which is downloaded the first time you
open the tab (about 1 MB compressed). While the tab is open, the pattern is checked again when you pause
typing.

### Reading the result

The tab keeps two things apart:

| Row                       | What it is                                                              |
| ------------------------- | ----------------------------------------------------------------------- |
| **recheck (theory)**      | recheck's analysis of the pattern                                       |
| **Ruby x.y.z (measured)** | The time Rubree's own Ruby took on the attack string that recheck found |

| recheck shows                         | Meaning                                                  |
| ------------------------------------- | -------------------------------------------------------- |
| ✅ Safe (linear / constant)           | No attack string was found, within recheck's limits      |
| ⚠️ Vulnerable (exponential)           | An attack string was found. The time grows exponentially |
| ⚠️ Vulnerable (2nd degree polynomial) | An attack string was found. The time grows polynomially  |
| Unknown                               | recheck could not judge, for example unsupported syntax  |

The mark turns into ⛔ when Ruby could not finish the attack string within 1 second either. A
vulnerable pattern can finish fast on Ruby, which has optimizations that recheck does not model,
such as the memoization of Ruby 3.2 and later. One fast run does not prove that the pattern is
safe for every input.

For a vulnerable pattern the tab also shows the **Hotspot**, the part of the pattern to look at,
and the **Attack string**. **Copy and open recheck** copies the pattern and opens the recheck
Playground; choose the Ruby dialect there.

### Try it

| Pattern     | Expected                                     |
| ----------- | -------------------------------------------- |
| `^a+$`      | Safe (linear)                                |
| `^(a\|a)*$` | Vulnerable (exponential), Ruby finishes fast |
| `(a)\1*$`   | ⛔ Vulnerable, Ruby is over 1 second         |

---

## 12. Permalink

![Permalink](screenshots/features/gif_permalink.gif)

The share icon at the top right copies a link with the pattern, test string, options,
substitution and the escape checkbox.

The data is after `#` in the URL (`#p=<encoded>`). Browsers do not send this part to a server,
but anyone who has the link can read it. Links in the older `?p=` format still work.

**Try it:** fill in a pattern, copy the link and open it in a new tab.

**Expected:** the editor comes back as it was.

---

## 13. Language

![Language](screenshots/features/gif_language.gif)

**EN / JP** at the top right switches between English and Japanese.

**Expected:** the page changes language and keeps what you typed.

---

## 14. Quick Reference

![Quick reference](screenshots/features/gif_quickref.gif)

The bottom of the page has a cheat sheet of Ruby regexp syntax: character classes, anchors,
special characters, quantifiers, groups and options. Click a token to copy it.

---

## Regenerating the animations

After a change to the screen, build the WASM app, start the PWA dev server and run
`node script/capture_screenshots.mjs`. See `/screenshot-guide`.
