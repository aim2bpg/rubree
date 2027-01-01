# Differences from Rubular

Rubree is inspired by [Rubular](https://rubular.com) and aims to give the same
match results. This page lists the places where it behaves differently on
purpose.

## Where your input goes

|              | Rubular               | Rubree                             |
| ------------ | --------------------- | ---------------------------------- |
| Matching     | On the Rubular server | In your browser (Ruby on WASM)     |
| Shared links | "make permalink"      | The data is in the link, after `#` |

Browsers do not send the part after `#` to a server. Anyone who has a shared
link can still read what is in it, so do not share a link that contains
passwords or other secrets.

## Ruby version

Rubular uses Ruby 2.5.9. Rubree uses Ruby 4.1. Some patterns may behave
differently because of the newer regular expression engine.

## Slashes in the pattern

Rubular asks you to write `\/` for a slash, and shows an error for a plain `/`.
Rubree accepts both.

## Match groups

A group can match an empty string, or match nothing at all. Rubular leaves both
blank. Rubree shows which one happened:

| Shown | Meaning                      |
| ----- | ---------------------------- |
| `""`  | The group matched empty text |
| `nil` | The group did not take part  |

## Features that Rubular does not have

- **Substitution**: preview the result of `gsub`
- **Interpret \n, \t, etc.**: a checkbox for the test string. It is off by
  default, so the text is used as you type it, the same as in Rubular.
- **Railroad diagram** of your pattern
- **Match steps**: a step-by-step replay of the match, with its backtracking, under the diagram
- **Ruby code** snippet for your pattern
- **ReDoS check**: runs
  [recheck](https://makenowjust-labs.github.io/recheck/) in your browser, then
  times its attack string on Rubree's Ruby
- **Time limit**: a match that runs for more than 1 second is stopped

## Browsers

Rubree supports Chrome and Edge only.
