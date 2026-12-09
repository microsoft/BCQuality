---
kind: action-skill
id: al-service-review
version: 1
title: AL service review
description: Reviews AL extensions of service management processes against BCQuality guidance.
inputs: [pr-diff, file-path, folder-path]
outputs: [findings-report]
bc-version: [all]
technologies: [al]
countries: [w1]
application-area: [all]
---

# AL service review

Reviews AL source changes against the `service` knowledge domain in BCQuality. This is a leaf action skill composed by `al-code-review`.

## Source

Use READ's **Bounded retrieval for review skills** workflow with `-Domain service`. Consume every catalog page across enabled layers before applying this leaf's Relevance and Worklist; preserve each exact catalog path and open complete bodies only for exact paths selected by the Worklist. If the helper or prepared index is unavailable or invalid, use READ's explicit path-discovery and bounded native-read fallback.

## Relevance

Apply READ's frontmatter matching rules against the task context. Use the target version from `app.json` when available and `[al]` for technologies. Retain conditionally applicable files only when configured; cap resulting confidence at `medium` and name every unknown dimension in the finding message.

Return `not-applicable` when the input contains none of the following: table extensions of service document, posted service document, `Service Ledger Entry`, `Warranty Ledger Entry` or `Service Contract Header`, or event subscribers to `Service-Post`, `Serv-Documents Mgt.`, `ServLedgEntries-Post` or `ServContractManagement`. Also review inputs that extend `Service Contract Line`, `Service Item`, `Service Item Line` or `Service Line`, or subscribe to `Serv-Posting Journals Mgt.`, `Service Item Line` or `Service Line`.

Before returning `not-applicable`, also admit a subscriber to `Item Jnl.-Post Line` that uses service context, such as a service order check or a lookup on `Service Item Line` or `Service Item`. For example, an `OnAfterInitItemLedgEntry` subscriber that only copies an inventory journal field to `Item Ledger Entry` does not qualify on its own.

## Worklist

Match relevant entries against the changed objects and subscribers named in Relevance. The following targeted checks cover the reviewable `service` articles:

- A subscriber to `OnAfterPostServiceDoc` declares a `PreviewMode` parameter, calls an external service directly or calls `Commit`, or code reads the posted service document with `Get` from an event raised before `Finalize` — `mirror-service-fields-and-follow-up-after-service-posting`.
- A field added to `Service Ledger Entry` is missing from one of the ordinary service-document insert paths required by the input, or service or warranty ledger entries are modified after posting — `carry-service-fields-to-service-and-warranty-ledger-entries`. Do not flag usage-only coverage when only usage entries need the field. Review contract-created entries against `service-contract-invoices-are-built-from-contract-service-ledger-entries`.
- A subscriber to `OnBeforeServLedgerEntrySaleInsert` reads `Service Contract Line` or is meant to fill contract invoice entries, an `OnServLedgEntryToServiceLineOnBeforeServLineInsert` subscriber reads `ServiceLedgerEntry` instead of `ServiceLedgerEntryParm`, a contract-line value is copied only in `OnCreateServiceLedgerEntryOnBeforeServLedgEntryInsert` when prepaid contracts are in scope, a per-contract value is written to `Service Header` when invoices can be combined, or logic in `OnBeforeCreateInvoice` / `OnAfterCreateInvoice` is expected to run for batch contract invoicing — `service-contract-invoices-are-built-from-contract-service-ledger-entries`.
- A `Service Item` field is mirrored on item, resource or journal tables with no copy on `Service Item Line` and `Service Line`, or a posting subscriber looks up the service item by the order number — `carry-service-item-fields-through-service-item-lines-and-posting`.

Resolve layer conflicts per READ. When no service knowledge exists, emit `no-knowledge`; when knowledge exists but no article matches the changed code, emit `completed` with no findings.

## Action

Evaluate every worklist article against the changed objects and the subscribers that touch the process.

- Emit `major` for a subscriber that modifies posted ledger entries, that performs external side effects during posting preview, that declares a parameter the publisher does not have, or that subscribes to an event that does not exist or is not available to the app's target.
- Emit `minor` for a missing copy path, a mismatched field number or a copy-and-modify subscriber on posted document tables.
- Do not emit applicability-only information.

Set confidence to `high` when the table extensions and subscribers involved are all visible, and `medium` when the source table extension or the target table is outside the input. Domain-scoped agent findings follow DO's precision bar and remain capped at `minor`/`medium`.

Provide `suggested-code` only for a complete, local replacement. Otherwise set `suggested-code-omission-reason`.

Outcome selection follows DO: `completed`, `no-knowledge`, `not-applicable`, `partial`, or `failed`.

## Output

Output conforms to the DO findings-report contract. Every finding this skill emits MUST set `findings[].domain` to `"Service"`. A populated example:

```json
{
  "skill": {
    "id": "al-service-review",
    "version": 1
  },
  "outcome": "completed",
  "summary": {
    "counts": {
      "blocker": 0,
      "major": 1,
      "minor": 0,
      "info": 0
    },
    "coverage": {
      "worklist-size": 1,
      "items-evaluated": 1
    }
  },
  "findings": [
    {
      "id": "microsoft/knowledge/service/carry-service-fields-to-service-and-warranty-ledger-entries.md",
      "severity": "major",
      "message": "The custom field is copied to Service Ledger Entry after posting by a modify loop. ServLedgEntries-Post builds the entries field by field, so the value should be set through its events during posting.",
      "location": {
        "file": "src/Service/ServiceZonePosting.Codeunit.al",
        "line": 16
      },
      "references": [
        {
          "path": "microsoft/knowledge/service/carry-service-fields-to-service-and-warranty-ledger-entries.md"
        }
      ],
      "confidence": "high",
      "domain": "Service",
      "suggested-code-omission-reason": "each ledger entry type needs its own event subscriber"
    }
  ],
  "suppressed": []
}
```

When no applicable knowledge is available, the report is:

```json
{
  "skill": {
    "id": "al-service-review",
    "version": 1
  },
  "outcome": "no-knowledge",
  "summary": {
    "counts": {
      "blocker": 0,
      "major": 0,
      "minor": 0,
      "info": 0
    },
    "coverage": {
      "worklist-size": 0,
      "items-evaluated": 0
    }
  },
  "findings": [],
  "suppressed": []
}
```

### Before returning

Validate the draft report before returning it. Save it to a temporary file and run
`tools/Validate-FindingsReport.ps1 -ReportPath <draft> -SourceRoot <review root> -SourcePaths <reviewed files> -RetrievedArticlePaths <every article path whose complete body Get-KnowledgeArticles returned>`
from the BCQuality root. If it reports errors, correct the draft and validate again; never return a report that fails.
Common corrections:

- Always include `suppressed`; emit `[]` when nothing was suppressed.
- Never emit `sub-results` or `skipped-sub-skills` from a leaf, not even as empty arrays.
- Omit optional fields instead of emitting empty or guessed values. Omit `suggested-code` and set `suggested-code-omission-reason` when there is no safe replacement. Omit `references[].sha` unless you were given the BCQuality commit SHA; never use a helper's content `sha256`.
- Keep `location.range.start-line` equal to `line`, and `items-evaluated` at most `worklist-size`.

If the validator cannot run, check these rules and the DO contract by hand. Either way this check is self-attestation; the consumer still validates the returned report.
