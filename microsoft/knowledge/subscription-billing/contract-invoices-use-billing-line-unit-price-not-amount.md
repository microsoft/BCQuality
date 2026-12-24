---
bc-version: [27..]
domain: subscription-billing
keywords: [billing-line, billing-proposal, unit-price, surcharge, discount, amount, onbeforeinsertbillinglineupdatebillingline, onafterupdatebillinglinefromsubscriptionline, create-billing-documents, underbilling]
technologies: [al]
countries: [w1]
application-area: [all]
---

# Contract invoices are priced from the billing line's Unit Price, not its Amount

## Description

In the `Subscription Billing` app, the billing proposal shows `Billing Line`.`Amount`, but `Create Billing Documents` (codeunit 8060) does not invoice that value. It groups the billing lines into one temporary line per subscription line and rebilling flag, and calculates the document line again from:

- the sum of `Unit Price` over the grouped billing lines;
- the `Discount %` of the first billing line in the group;
- the quantity of the `Subscription Header`, not `Service Object Quantity` on the billing line.

During document creation, `Amount` only decides between an invoice and a credit memo. It is also copied to `Billing Line Archive` when the document is posted. A surcharge, discount or prorated value written to `Amount` alone is therefore visible in the proposal and missing from the invoice, without an error. Vendor contracts work the same way: `Unit Price` becomes `Direct Unit Cost`.

The event matters too. `Billing Proposal` (codeunit 8062) raises `OnAfterUpdateBillingLineFromSubscriptionLine` before it calculates `Unit Price` and `Amount`, so values assigned to those two fields there are overwritten. `OnBeforeInsertBillingLineUpdateBillingLine` runs after the calculation and just before the insert.

Example: price 100 per month, quantity 3, an 8% surcharge, two months billed together. Raising only `Amount` gives two proposal lines of 324, 648 in total. The invoice line is 3 x 200 = 600. With `Unit Price` raised to 108, both are 648.

## Best Practice

Adjust `Unit Price` in `OnBeforeInsertBillingLineUpdateBillingLine` and round it to the currency's `Unit-Amount Rounding Precision`. Then calculate `Amount` again from `Unit Price`, `Service Object Quantity` and `Discount %`, rounded to `Amount Rounding Precision`. No `Modify` is needed. The proposal, the choice of document type and the invoice then use the same price. The app calculates the line again before it raises the event, so changing the billing period does not apply the surcharge twice.

One subscription line often has several billing lines, one per billing period. Express a discount that applies to only some periods in `Unit Price`, because only the first line's `Discount %` reaches the invoice.

Usage-based lines are different. When open `Usage Data Billing` rows exist for the period, the invoice price is calculated from those rows and replaces the billing line price. Leave such lines out of this subscriber, as the sample does.

See sample: [`contract-invoices-use-billing-line-unit-price-not-amount.good.al`](contract-invoices-use-billing-line-unit-price-not-amount.good.al).

## Anti Pattern

- Changing `Billing Line`.`Amount` in a `Billing Proposal` subscriber, or when inserting own billing lines, without the matching `Unit Price`.
- Assigning `Unit Price` or `Amount` in `OnAfterUpdateBillingLineFromSubscriptionLine`.
- Changing only `Unit Price` and leaving the old `Amount`. The invoice is right, but the proposal and the choice between invoice and credit memo use the old value.
- Giving billing lines of one subscription line different `Discount %` values and expecting each one on the invoice.

Do not report under this article:

- Code that sets the document line's own price or quantity in `OnBeforeInsertSalesLineFromContractLine` or `OnBeforeInsertPurchaseLineFromContractLine`; see [contract invoices are locked once created](contract-invoice-documents-are-locked-set-values-before-insert.md).
- Code that only reads or totals `Amount`.
- A rounding difference of a few cents between several billing lines and their single invoice line. Each `Amount` is rounded separately and the invoice line is rounded once.

See sample: [`contract-invoices-use-billing-line-unit-price-not-amount.bad.al`](contract-invoices-use-billing-line-unit-price-not-amount.bad.al).

## References

- [Billing Proposal, event order around the calculation](https://github.com/microsoft/BCApps/blob/570c65a78358e95e9afc86213ba049f4fe63e09a/src/Apps/W1/Subscription%20Billing/App/Billing/Codeunits/BillingProposal.Codeunit.al#L431-L438) and [calculation of `Unit Price` and `Amount`](https://github.com/microsoft/BCApps/blob/570c65a78358e95e9afc86213ba049f4fe63e09a/src/Apps/W1/Subscription%20Billing/App/Billing/Codeunits/BillingProposal.Codeunit.al#L508-L528).
- [Create Billing Documents, sales line quantity, price and discount](https://github.com/microsoft/BCApps/blob/570c65a78358e95e9afc86213ba049f4fe63e09a/src/Apps/W1/Subscription%20Billing/App/Billing/Codeunits/CreateBillingDocuments.Codeunit.al#L284-L291), [purchase line](https://github.com/microsoft/BCApps/blob/570c65a78358e95e9afc86213ba049f4fe63e09a/src/Apps/W1/Subscription%20Billing/App/Billing/Codeunits/CreateBillingDocuments.Codeunit.al#L445-L451), [grouping of billing lines](https://github.com/microsoft/BCApps/blob/570c65a78358e95e9afc86213ba049f4fe63e09a/src/Apps/W1/Subscription%20Billing/App/Billing/Codeunits/CreateBillingDocuments.Codeunit.al#L860-L894) and [price from usage data](https://github.com/microsoft/BCApps/blob/570c65a78358e95e9afc86213ba049f4fe63e09a/src/Apps/W1/Subscription%20Billing/App/Billing/Codeunits/CreateBillingDocuments.Codeunit.al#L366-L405).
- [Billing Line, document type from the total `Amount`](https://github.com/microsoft/BCApps/blob/570c65a78358e95e9afc86213ba049f4fe63e09a/src/Apps/W1/Subscription%20Billing/App/Billing/Tables/BillingLine.Table.al#L315-L340).
- [Recurring billing, several proposal lines per subscription line](https://learn.microsoft.com/en-us/dynamics365/business-central/srb/recurring-billing).
