---
bc-version: [28]
domain: ui
keywords: [controladdin, usercontrol, onpagebackgroundtaskcompleted, enqueuebackgroundtask, client-callback, render-pending]
technologies: [al, javascript]
countries: [w1]
application-area: [all]
---

# Defer control add-in rendering from page background task completion

## Description

`OnPageBackgroundTaskCompleted` receives results in the page's parent session, but still restricts client UI operations. In a contributor-reported Business Central online 28.2 incident, calling a control add-in's `Render` procedure from this trigger raised a client-callback error even though the background calculation had completed. The specific add-in behavior is empirical evidence from that environment; the version filter scopes this contribution to BC 28 and does not establish that other versions are unaffected.

## Best Practice

For this callback restriction, check the completed `TaskId`, store the result in page state, and mark rendering pending. Invoke the add-in procedure later from a client-originated add-in event, after its readiness event, and consume the pending state so unchanged data is not sent repeatedly. For record-bound pages, also invalidate pending state when the current record changes and reject results belonging to a previous context.

Do not flag assignments to page variables bound to controls, or supported notifications, merely because they occur in the completion trigger. These are distinct from invoking a JavaScript procedure through a `usercontrol`. Do not recommend `CurrPage.Update()` as a workaround: it has no effect in this trigger. A render invocation is not an acknowledgement that JavaScript displayed the result; use an explicit application-level acknowledgement if that guarantee is required.

If the deferred event is periodic, follow [Serialize control add-in AL calls and keep payloads small](control-addin-throttle-al-calls-and-payload-size.md). Deferring rendering must not introduce overlapping polling calls.

See sample: [`control-addin-defer-render-from-background-task.good.al`](control-addin-defer-render-from-background-task.good.al). It models a fixed-context CardPart with a ready add-in; its AL interface is included, while browser rendering and event scheduling are outside this AL-only demonstration.

## Anti Pattern

Calling `CurrPage.<usercontrol>.<procedure>(...)` directly or through a helper reachable from `OnPageBackgroundTaskCompleted`, assuming that completion permits unrestricted client callbacks. Trace the call to the declared control add-in procedure; an ordinary AL helper that only stores results is not this defect.

See sample: [`control-addin-defer-render-from-background-task.bad.al`](control-addin-defer-render-from-background-task.bad.al).

## References

[OnPageBackgroundTaskCompleted](https://learn.microsoft.com/dynamics365/business-central/dev-itpro/developer/triggers-auto/page/devenv-onpagebackgroundtaskcompleted-page-trigger) and [Page background tasks](https://learn.microsoft.com/dynamics365/business-central/dev-itpro/developer/devenv-page-background-tasks#coding-the-background-task-completion-trigger-to-handle-the-results) document the general UI restrictions, permitted variable/control updates and notifications, and the ineffective `Update` call. They do not explicitly name the reported `Render` failure. The proposed deferred-render workaround was reported as compiled and deployed; visual confirmation in the affected environment remains pending.
