---
bc-version: [all]
domain: sales-purchase
keywords: [purchase-header, buy-from-vendor-no, pay-to-vendor-no, currency-code, prices-including-vat, validate, invoice-import]
technologies: [al]
countries: [w1]
application-area: [all]
---

# Apply imported purchase currency and VAT settings after vendor validation

## Description

On a new purchase invoice, validating `Buy-from Vendor No.` can also validate `Pay-to Vendor No.`. The standard pay-to validation copies both `Currency Code` and `Prices Including VAT` from the pay-to vendor, which may be a different vendor. A background import can therefore finish with valid but unintended header values even when it used `Validate` for every field.

## Best Practice

When the source invoice determines the currency or price basis, validate the buy-from vendor first and resolve any explicit pay-to override. Then validate the supplied overrides on the resulting header before creating priced lines. Preserve vendor defaults for fields the source does not specify. Distinguish an omitted currency from an explicit blank code for local currency, and an omitted VAT flag from an explicit `false`.

For example, if the pay-to vendor defaults to EUR and net prices but the import requires USD and gross prices, the header must still specify USD and gross prices when the first line is created. See [how the header controls line prices](../data-modeling/document-line-prices-follow-prices-including-vat.md).

See sample: [`apply-imported-purchase-values-after-vendor-validation.good.al`](apply-imported-purchase-values-after-vendor-validation.good.al).

## Anti Pattern

An import applies an authoritative currency or VAT setting, then validates a vendor on the same header along a path that can replace it. Trace through implicit pay-to validation and helpers. Report the affected field only if the import uses the overwritten value without restoring it or rejecting a mismatch.

Do not flag intentional vendor defaults, an override applied after the final vendor change, or a path that verifies the final values before continuing. This rule does not prescribe a relative order between currency and VAT, or a way to reprice existing lines.

See sample: [`apply-imported-purchase-values-after-vendor-validation.bad.al`](apply-imported-purchase-values-after-vendor-validation.bad.al).

## References

- [Purchase Header — buy-from validation selects the pay-to vendor](https://github.com/microsoft/BCApps/blob/7196ae995e036cc8a0ce6c4ec7ab5bf11754d88c/src/Layers/W1/BaseApp/Purchases/Document/PurchaseHeader.Table.al#L157-L164).
- [Purchase Header — pay-to validation assigns prices including VAT and currency, then validates currency](https://github.com/microsoft/BCApps/blob/7196ae995e036cc8a0ce6c4ec7ab5bf11754d88c/src/Layers/W1/BaseApp/Purchases/Document/PurchaseHeader.Table.al#L285-L295).
