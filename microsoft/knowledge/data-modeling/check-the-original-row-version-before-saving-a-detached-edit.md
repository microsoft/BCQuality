---
bc-version: [22..]
domain: data-modeling
keywords: [systemrowversion, systemid, systemmodifiedat, temporary-table, readisolation, updlock, concurrency, modify]
technologies: [al]
countries: [w1]
application-area: [all]
---

# Check the original row version before saving a detached edit

## Description

An AL page can collect edits in a temporary buffer and later use a fresh `Get` to update the persistent record. A competing edit committed before that lookup is already in the fresh record. Checking only that the row still exists, or comparing two values from that fresh read, loses the version the user actually edited. Taking an update lock at save time alone cannot reveal an earlier change.

## Best Practice

When the contract requires rejecting stale edits, retain the original persistent row's company, key, `SystemId` and `SystemRowVersion` in trusted session state when populating the buffer. At save, resolve and authorize the intended company and row again. In a short write transaction, read the persistent row for update, reject missing, replaced or changed rows, then validate and apply only permitted edits. Keep the comparison and write together without an intervening commit. Handle conflicts by reloading the current values.

The sample uses instance-level `ReadIsolation` on a current-company record. Other strategies that enforce the same version precondition are valid. Do not prescribe an additional lock for every bound page or treat a temporary row's system fields as proof of the persistent version. A merge policy that deliberately accepts intervening changes needs different checks.

See sample: [`check-the-original-row-version-before-saving-a-detached-edit.good.al`](check-the-original-row-version-before-saving-a-detached-edit.good.al).

## Anti Pattern

Read a fresh record on save, check only its identity, and overwrite an intervening edit with an older buffered value. The same row can have the same `SystemId` throughout both edits.

See sample: [`check-the-original-row-version-before-saving-a-detached-edit.bad.al`](check-the-original-row-version-before-saving-a-detached-edit.bad.al).

## References

- [Table system fields, identity and SQL row version](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/devenv-table-system-fields)
- [Record instance isolation and read-before-write](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/devenv-read-isolation)
- [Record.ReadIsolation runtime availability](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/methods-auto/record/record-readisolation-method)
