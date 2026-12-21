---
bc-version: [all]
domain: ui
keywords: [cue, cuegroup, drill-down, ondrilldown, drilldownpageid, flowfield, calcformula, count-mismatch]
technologies: [al]
countries: [w1]
application-area: [all]
---

# A cue's drill-down must open the records the cue counts

## Description

A cue tile shows a number, and clicking it should list the records behind that number. When the list opens a broader or different set than the cue counted, the user sees a tile that says 12 and a list of 340 rows, and cannot tell which is wrong. The compiler and analyzers do not compare the two, and the mismatch spans three places: the cue's `CalcFormula` (or the code that computes the value), the drill-down target, and any filter that target applies.

The drill-down is derived from the cue's formula only while the cue stays a plain FlowField. An `OnDrillDown` trigger overrides the `DrillDownPageId` of the FlowField, so its code owns the filters. A cue whose value is computed in code, for example in a page background task, has no formula for the platform to derive anything from, so `DrillDownPageId` alone opens the page unfiltered.

## Best Practice

When a cue has an `OnDrillDown` trigger, or is not a FlowField, check that the filters the drill-down applies match the filters that produce the count: the same fields and the same values. Prefer a plain FlowField with `DrillDownPageId` and no `OnDrillDown`, so the two cannot drift apart. When the count is computed in code, share one procedure that sets the filters between the count and the drill-down.

Before reporting a mismatch, apply `page-effective-filter-may-live-outside-the-diff`: the target page's `SourceTableView`, its `OnOpenPage`, or a subscriber can add filters this code does not show. Report only when the filters visible in the changed code differ, or when no filter is applied anywhere you can see and the target is a plain list of the counted table.

See sample: [`cue-drill-down-must-open-what-the-cue-counts.good.al`](cue-drill-down-must-open-what-the-cue-counts.good.al).

## Anti Pattern

An `OnDrillDown` trigger that opens the counted table's list with fewer filters than the `CalcFormula` (for example it drops a `Status` condition), or a non-FlowField cue with `DrillDownPageId` and no filtering code. The signal is a count whose conditions you can read in one place and a drill-down whose conditions you can read in another, and they differ.

See sample: [`cue-drill-down-must-open-what-the-cue-counts.bad.al`](cue-drill-down-must-open-what-the-cue-counts.bad.al).

## References

- [DrillDownPageId property](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/properties/devenv-drilldownpageid-property)
- [OnDrillDown (Page Field) trigger](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/triggers-auto/pagefield/devenv-ondrilldown-pagefield-trigger)
- [FlowFields overview](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/devenv-flowfields)
- [Creating and customizing cues](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/devenv-cues-action-tiles)
