---
bc-version: [all]
domain: privacy
keywords: [data-classification, pii, gdpr, customer-content, table-field, under-classified]
technologies: [al]
countries: [w1]
application-area: [all]
---

# Classify sensitive table fields according to the data they hold

## Description

`DataClassification` describes what a field stores. An explicit `ToBeClassified` is an unresolved placeholder. In BC 29 (runtime 18), the compiler emitted `CustomerContent` in the generated XML when a table and its Normal field both omitted the property, and when a `tableextension` omitted it on an added Normal field. That XML value does not establish AS0016 compliance.

## Best Practice

Do not report a missing field property when a Normal field declared directly on a table inherits a suitable, explicitly declared table classification. In BC 29, AS0016 reported an omitted Normal-field property on a persistent table when the table's classification was absent or `ToBeClassified`. It also reported the omission on a Normal field added by a `tableextension` to a persistent table, regardless of the target table's default. AS0016 did not report those omissions on `TableType = Temporary` tables in the same check; see [table-level classification](table-level-data-classification-cascades.md).

Set `DataClassification` to the value that matches the data the field actually stores. A `Customer."E-Mail"`-style field is `CustomerContent` (data belonging to the tenant's customers); a personal identifier such as an employee number or user ID is `EndUserIdentifiableInformation` or `EndUserPseudonymousIdentifiers` depending on whether it is directly identifying. A field that identifies an organization rather than a person — a company registration or VAT registration number — is `OrganizationIdentifiableInformation`, and a financial account identifier such as a bank account number or IBAN is `AccountData`. Choose the classification at field definition time — fixing it later is a schema change.

See sample: [`data-classification-required-on-pii-fields.good.al`](data-classification-required-on-pii-fields.good.al).

## Anti Pattern

Classifying a customer's secondary email address as `SystemMetadata` misdescribes customer content. If the field inherits that value from its declaring table, identify the table default and the email stored in the field: the defect is an inappropriate inherited value, not a missing declaration.

See sample: [`data-classification-required-on-pii-fields.bad.al`](data-classification-required-on-pii-fields.bad.al).
