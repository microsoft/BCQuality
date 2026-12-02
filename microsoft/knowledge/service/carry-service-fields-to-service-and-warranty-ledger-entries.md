---
bc-version: [all]
domain: service
keywords: [service-ledger-entry, warranty-ledger-entry, servledgentries-post, onbeforeservledgerentryinsert, onbeforewarrantyledgerentryinsert, servcontractmanagement, service-contract, onbeforeservheadermodify, service-line]
technologies: [al]
countries: [w1]
application-area: [all]
---

# Carry fields to service and warranty ledger entries from ordinary service documents

## Description

Codeunit `"ServLedgEntries-Post"` builds `Service Ledger Entry` rows field by field from the service header, service line and service item line. It has several insert paths, each with its own event raised just before the `Insert`:

- usage on posting: `OnBeforeServLedgerEntryInsert(var ServiceLedgerEntry; ServiceLine; ServiceItemLine; ServiceHeader)`;
- sale on invoicing: `OnBeforeServLedgerEntrySaleInsert(var ServiceLedgerEntry; ServiceLine; ServiceItemLine; ServiceHeader)`;
- credit memo: `OnInsertServLedgEntryCrMemoOnBeforeServLedgEntryInsert(var ServiceLedgerEntry; ServiceHeader; ServiceLine)`;
- credit memo usage: `OnInsertServLedgerEntryCrMUsageOnBeforeServLedgEntryInsert(var ServiceLedgerEntry; ServiceHeader; ServiceLine)`.

`Warranty Ledger Entry` rows are built in the same codeunit and raise `OnBeforeWarrantyLedgerEntryInsert(var WarrantyLedgerEntry; ServiceLine)`. The parameter order differs between the events, so a subscriber written for one does not match another.

These hooks cover ordinary service-document posting. `ServContractManagement` can insert service ledger entries before contract invoicing; invoicing later closes those existing entries, so the four hooks do not populate them. See [service contract invoices are built from contract service ledger entries](service-contract-invoices-are-built-from-contract-service-ledger-entries.md) for contract creation and credit paths.

## Best Practice

Add the field to `Service Ledger Entry` and subscribe to each insert event required by the business scope. The sample covers usage, sale, credit memo and credit memo usage from ordinary service documents. Add the field to `Warranty Ledger Entry` and use `OnBeforeWarrantyLedgerEntryInsert` only when warranty analysis needs it.

See sample: [`carry-service-fields-to-service-and-warranty-ledger-entries.good.al`](carry-service-fields-to-service-and-warranty-ledger-entries.good.al).

## Anti Pattern

Subscribe only to `OnBeforeServLedgerEntryInsert` when sale or credit memo entries also need the value. The same subscriber is sufficient for a usage-only requirement. Do not repair missing coverage by modifying posted entries; see [do not modify or delete posted ledger entries](../finance/do-not-modify-or-delete-posted-ledger-entries.md).

See sample: [`carry-service-fields-to-service-and-warranty-ledger-entries.bad.al`](carry-service-fields-to-service-and-warranty-ledger-entries.bad.al).

## References

- [ServLedgEntries-Post, service and warranty ledger inserts](https://github.com/microsoft/BCApps/blob/e98908c676e733b5519c84e3cb2eca62ae7aeb03/src/Layers/W1/BaseApp/Service/Posting/ServLedgEntriesPost.Codeunit.al).
