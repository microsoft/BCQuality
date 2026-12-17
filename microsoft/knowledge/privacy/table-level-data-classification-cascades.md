---
bc-version: [all]
domain: privacy
keywords: [data-classification, table-level, field-inheritance, tableextension, appsourcecop, as0016, false-positive]
technologies: [al]
countries: [w1]
application-area: [all]
---

# Table-level DataClassification is inherited by fields

## Description

A Normal field declared directly on a table inherits its explicitly declared `DataClassification` unless the field overrides it. A Normal field added by a `tableextension` does not inherit the target table's value. [FlowFields and FlowFilters](flowfield-flowfilter-classification-systemmetadata.md) are a separate case.

## Best Practice

Use a table default that describes the data and override it for fields that store a different kind of data. On a persistent table, classify extension-added Normal fields explicitly; repeating a valid default on fields declared directly on the table is unnecessary.

In BC 29 (runtime 18), the compiler's generated XML and [AppSourceCop AS0016](https://learn.microsoft.com/dynamics365/business-central/dev-itpro/developer/analyzers/appsourcecop-as0016) distinguish these cases:

| Normal field declaration | Classification in generated XML | AS0016 on a persistent table |
|---|---|---|
| Direct field and table both omit the property | `CustomerContent` | Reported |
| Direct field omits the property; table declares a value | Table's declared value | Reported only for `ToBeClassified` |
| Extension-added field omits the property | `CustomerContent`, regardless of target table's value | Reported |
| Direct or extension-added field declares a value | Field's declared value | Reported only for `ToBeClassified` |

For these same declarations on `TableType = Temporary` tables, the XML values were the same but AS0016 was not reported. This concerns the table definition, not a temporary record variable over a persistent table. Neither compiler output nor analyzer silence establishes runtime behavior or whether the classification fits the data.

See sample: [`table-level-data-classification-cascades.good.al`](table-level-data-classification-cascades.good.al).

## Anti Pattern

Reporting `ToBeClassified` just because the field property is absent, or dismissing an AS0016 finding because the generated XML says `CustomerContent`. A wrong inherited value is a different finding: identify the table default and the field data that does not fit it.
