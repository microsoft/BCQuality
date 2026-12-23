---
bc-version: [17..]
domain: telemetry
keywords: [telemetry, logmessage, event-id, sessionlogmessage, kql]
technologies: [al]
countries: [w1]
application-area: [all]
---

# Query the emitted Session.LogMessage event ID

## Description

A [stable event ID](telemetry-event-id-stable-unique.md) can still yield an empty dashboard. [Business Central prefixes the emitted value with `AL`](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/devenv-instrument-application-for-telemetry-app-insights) for `Session.LogMessage`. The lowercase `al` prefix applies to [custom dimension keys](keep-custom-dimension-schema-stable.md).

## Best Practice

Keep the registered ID in AL. For a call with `'QS0042'`, filter Application Insights traces on `customDimensions.eventId == 'ALQS0042'`. Preserve any publisher prefix in the original ID.

See sample: [`query-emitted-event-id.good.al`](query-emitted-event-id.good.al).

## Anti Pattern

Comparing the emitted event ID directly with `'QS0042'` misses that event. Fix the query and leave the producer unchanged. Only flag a mismatch when the query targets that specific call. A literal in AL alone is insufficient evidence, and a query helper may already add the prefix.

See sample: [`query-emitted-event-id.bad.al`](query-emitted-event-id.bad.al).
