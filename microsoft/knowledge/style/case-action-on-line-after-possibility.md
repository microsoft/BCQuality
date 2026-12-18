---
bc-version: [all]
domain: style
keywords: [case, statement, formatting, possibility, action, line-break]
technologies: [al]
countries: [w1]
application-area: [all]
---

# `case` action goes on the line after the possibility

## Description

In an AL `case` statement, the action for each label is written on the line that follows the label, not on the same line. `'A': Letter2 := '10';` on a single line is the discouraged form; the convention is `'A':` on one line and `Letter2 := '10';` on the next, indented one level deeper. This also applies when the action is a `begin … end` block: `begin` goes on the line after the label, indented one level, and `end;` aligns with it. This is how the AL formatter lays out a case action, and it matches the [Microsoft Learn case statement conventions](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/devenv-al-control-statements#case-statements). It differs from `then begin` and `do begin`, where `begin` stays on the same line. The `else` branch of a `case` is not a label, so `else begin` stays together.

## Best Practice

Each case label sits on its own line, terminated by `:`. The action below it is indented one level. Multi-statement actions open with `begin` on the line after the label and close with `end;` aligned with that `begin`.

See sample: [`case-action-on-line-after-possibility.good.al`](case-action-on-line-after-possibility.good.al).

## Anti Pattern

`'A': Letter2 := '10';` (single-line label and action), and `'C': begin Letter2 := '12'; DoSomething(); end;` (everything on one line including the block body). Both defeat per-line diff review and crowd the control flow. Do not move `begin` up onto the label line (`'C': begin`) either: the AL formatter moves it back to the next line, so the code changes on every format.

See sample: [`case-action-on-line-after-possibility.bad.al`](case-action-on-line-after-possibility.bad.al).
