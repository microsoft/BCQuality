---
bc-version: [all]
domain: performance
keywords: [setloadfields, missing-setloadfields, wide-table, get, findfirst, findlast, findset, repeat, setrange, setfilter]
technologies: [al]
countries: [w1]
application-area: [all]
---

# Call SetLoadFields before reading wide base tables

## Description

A Get, FindFirst, FindLast or FindSet on a wide base-application table with no SetLoadFields before it is a finding, even though the table definition is outside the diff. This is Sysco review policy: reviews kept missing a read of a wide base-application table with no `SetLoadFields` before it. The reviewer could not see the table definition in the diff, so it could not prove the table was wide, and the finding was dropped as "depends on code outside the diff". This article settles that question for the tables listed below: each has far more than ten normal fields in the base application, before any table extensions are added, so the table-width test in [use SetLoadFields for partial records](../../../microsoft/knowledge/performance/use-setloadfields-for-partial-records.md) is already met. Do not drop a finding because the table definition is not in the diff.

Listed wide tables: `Customer`, `Vendor`, `Item`, `Item Variant`, `Stockkeeping Unit`, `Contact`, `Resource`, `Employee`, `Fixed Asset`, `Bank Account`, `Location`, `Job`, `Job Task`, `Job Planning Line`, `Sales Header`, `Sales Line`, `Purchase Header`, `Purchase Line`, `Sales Invoice Header`, `Sales Invoice Line`, `Sales Cr.Memo Header`, `Sales Cr.Memo Line`, `Sales Shipment Header`, `Sales Shipment Line`, `Purch. Rcpt. Header`, `Purch. Rcpt. Line`, `Purch. Inv. Header`, `Purch. Inv. Line`, `Purch. Cr. Memo Hdr.`, `Purch. Cr. Memo Line`, `Return Receipt Header`, `Return Receipt Line`, `Return Shipment Header`, `Return Shipment Line`, `Transfer Header`, `Transfer Line`, `Production Order`, `Prod. Order Line`, `Prod. Order Component`, `Service Header`, `Service Line`, `Assembly Header`, `Assembly Line`, `Warehouse Activity Header`, `Warehouse Activity Line`, `Warehouse Receipt Line`, `Warehouse Shipment Line`, `Warehouse Entry`, `Item Ledger Entry`, `Value Entry`, `G/L Entry`, `Cust. Ledger Entry`, `Vendor Ledger Entry`, `Detailed Cust. Ledg. Entry`, `Detailed Vendor Ledg. Entry`, `Bank Account Ledger Entry`, `Job Ledger Entry`, `Res. Ledger Entry`, `FA Ledger Entry`, `Gen. Journal Line`, `Item Journal Line`, `Job Journal Line`, `Requisition Line`. A table that this app or its dependencies extends with a `tableextension` also counts as wide.

This article adds to the Microsoft article and does not replace it. The Microsoft article still decides which fields to list, where to put the call, by-value helpers and report dataitems.

## Best Practice

Before a `Get`, `FindFirst`, `FindLast` or `FindSet` on a non-temporary record variable of a listed wide table, call `SetLoadFields` with the normal fields that the code, and the helpers the record is passed to, actually read. Put the call after any `SetRange`/`SetFilter` and immediately before the read. Primary-key fields and filtered fields load automatically and do not need to be listed.

A single `Get`, `FindFirst` or `FindLast` is not a loop, so the shared article's exemption for ten or fewer iterations does not apply to it.

Do not report a read when any of these applies:

- the record variable is temporary;
- the same record variable is then used in `Insert`, `Delete`, `Rename`, `TransferFields`, `Modify(true)`, `Validate`, or copied into a temporary record (see [skip SetLoadFields on write and copy paths](../../../microsoft/knowledge/performance/skip-setloadfields-on-write-and-transferfields.md)), because table triggers and full-row operations read fields the diff cannot see;
- the record is passed to `Page.Run`/`Page.RunModal`, `Report.Run`/`Report.RunModal`, `Codeunit.Run`, an integration event, or a base-application procedure whose field usage is not visible;
- a `SetLoadFields`, `AddLoadFields` or `SetBaseLoadFields` call already governs that read;
- the code reads most of the record's fields;
- the read is a `FindSet` loop that the code limits to ten or fewer rows.

## Anti Pattern

A `Get`, `FindFirst`, `FindLast` or `FindSet` on a listed wide table, with no load-field call before it, after which the code reads only a few fields and none of the exemptions above applies. Report it against the read statement. The usual fix is to insert one `SetLoadFields(...)` line just before the read, listing the fields the code reads.

See sample: [`setloadfields-before-reading-wide-base-tables.bad.al`](setloadfields-before-reading-wide-base-tables.bad.al).

See sample: [`setloadfields-before-reading-wide-base-tables.good.al`](setloadfields-before-reading-wide-base-tables.good.al).

## References

- [Using partial records](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/devenv-partial-records): performance rationale, table-extension cost, and usage guidelines.
- [Record.SetLoadFields method](https://learn.microsoft.com/en-us/dynamics365/business-central/dev-itpro/developer/methods-auto/record/record-setloadfields-method): automatically loaded fields and normal-field restrictions.
