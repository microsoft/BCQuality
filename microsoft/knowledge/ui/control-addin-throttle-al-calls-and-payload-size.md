---
bc-version: [20..]
domain: ui
keywords: [control-add-in, invokeextensibilitymethod, success-callback, throttling, payload, reduced-functionality, polling, setinterval, visibility]
technologies: [javascript]
countries: [w1]
application-area: [all]
---

# Serialize control add-in AL calls and keep payloads small

## Description

`InvokeExtensibilityMethod` crosses from a control add-in into the Business Central service. Calls that outpace completion can fill the communication channel, trigger reduced-functionality warnings, and be queued, throttled, or rejected; even small periodic calls can cause this while the component still displays data. An oversized single payload can also be rejected immediately.

## Best Practice

Bound traffic using completion callbacks. For periodic updates, keep at most one call outstanding per polling loop and schedule the next call after completion plus a delay. Handle both callbacks. A nonessential poll that is safe to repeat may schedule another attempt after an error with a bounded delay; choose the cadence for the component rather than treating any interval as universally safe. For purely visual updates that need no background refresh, avoid issuing new calls while the browser document is hidden. Prevent duplicate polling loops within the same add-in instance and stop scheduling when it is disposed. Different add-in instances still contribute separate traffic.

For data transfers, send byte-bounded chunks and invoke the next AL event only from the previous call's completion callback. Handle the error callback and stop until the caller explicitly retries or discards the failed chunk; mutations require an application-level recovery/deduplication policy before retrying. Measure the serialized argument array, reserve transport headroom below the server's `ClientServicesMaxUploadSize`, and reject an individual item that exceeds the configured budget.

Callbacks report the client invocation outcome, not an AL business result or exception details. Coordinate transport with them, but use a separate AL-to-JavaScript procedure call when a business result must be communicated. Removing a chunk from the transport queue is not proof that its business operation committed.

See sample: [`control-addin-throttle-al-calls-and-payload-size.good.js`](control-addin-throttle-al-calls-and-payload-size.good.js). Its chunk transfer and optional repeat-safe polling function illustrate independent scenarios. The polling delays are examples; hidden-tab time, invocation duration, and client queuing can extend the visible refresh latency.

## Anti Pattern

Calling `InvokeExtensibilityMethod` on an interval without tracking completion, recursively creating intervals, starting duplicate polling loops, retrying mutations without a recovery policy, or serializing an entire unbounded dataset into one call. These patterns can overwhelm the client-service channel, repeat side effects, or exceed the upload limit. Do not flag `setInterval` merely by name when a guard already prevents calls from overlapping.

See sample: [`control-addin-throttle-al-calls-and-payload-size.bad.js`](control-addin-throttle-al-calls-and-payload-size.bad.js).

## Source

[Control add-in performance best practices](https://learn.microsoft.com/dynamics365/business-central/dev-itpro/developer/devenv-control-addin-bestpractices), [InvokeExtensibilityMethod](https://learn.microsoft.com/dynamics365/business-central/dev-itpro/developer/methods/devenv-invokeextensibility-method), and [control add-in resiliency](https://learn.microsoft.com/dynamics365/business-central/across-controladdin-resiliency) explain communication limits and callbacks. Pausing nonessential hidden-document polling and the sample's delay policy are implementation recommendations, not Business Central platform requirements.
