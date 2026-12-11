---
bc-version: [all]
domain: sales-purchase
keywords: [posting-check, onafterchecksalesdoc, credit-memo, corrective-credit-memo, cancel-posted-invoice, correct-posted-sales-invoice, inherited-values, payment-method, e-document-check, copy-document-mgt]
technologies: [al]
countries: [w1]
application-area: [all]
---

# Posting checks must accept credit memos the system creates

## Description

A posting check that rejects a value on credit memos also rejects the credit memo that Cancel creates. `Correct Posted Sales Invoice` and `Correct Posted Purch. Invoice` copy the header of the posted invoice with `TransferFields`, so the credit memo inherits its payment method, payment terms, bank account, bill-to data and any custom field. Cancel then posts that credit memo in the same run, so the user has no step in which to change the inherited value. A credit memo that gets the value from the customer or vendor, or from a manual Copy Document, hits the same error, but there the user can still change it before posting.

Return orders are not part of this failure. Cancel and Correct create a credit memo, and a return order filled by Copy Document or Get Posted Document Lines to Reverse is open for editing before it is posted. A check that rejects only return orders is an ordinary validation.

Rules of this kind run in several places: `OnAfterCheckSalesDoc` and `OnAfterCheckPurchDoc`, the post restriction events, and checks that a framework calls from posting, such as the `Check` of an E-Document format; see [e-document creation runs after the posting commit](../e-documents/e-document-creation-runs-after-the-posting-commit.md). A typical case is a value that is valid on an invoice but has no meaning on a credit memo, such as a direct debit payment method. If the check raises an error, Cancel fails with nothing posted, and the same error appears for every credit memo of that customer.

The rule is correct for a document that a user builds by hand. It is wrong as a posting gate for a document that the user cannot edit before it is posted.

## Best Practice

Before adding a check that depends on the document type, list every way a credit memo comes into existence: manual entry, Copy Document, Get Return Receipt Lines, the Cancel and Correct actions, and code that posts. Ask which of them let the user change the value being checked.

When the value is inherited and is not meaningful on a credit memo, derive the effective value in the consumer instead of rejecting the document. For an export, map the inherited value to the one that is valid for a credit memo and leave the field on the document unchanged, because other processes may read it. Keep an error for a value the user can correct before posting, or for a value that is missing and cannot be derived. Check the origin only through data that is stored on the document, not through the call stack.

Test the rule through the real creation path: post an invoice that has the problematic value, run `Correct Posted Sales Invoice` to create the credit memo, and assert that posting succeeds or fails with the intended message. A test that builds the credit memo by hand and sets the field does not cover this path. See [a corrective credit memo copies custom fields from the posted invoice](corrective-credit-memo-copies-custom-fields-from-the-posted-invoice.md) for what else comes back with the copy.

See sample: [`posting-checks-must-accept-credit-memos-the-system-creates.good.al`](posting-checks-must-accept-credit-memos-the-system-creates.good.al).

## Anti Pattern

Add a subscriber or format check that matches the credit memo document type, alone or together with return orders, and raises an error or `TestField` on a header field that `Correct Posted Sales Invoice` or `Correct Posted Purch. Invoice` copies from the posted invoice. Tests that create the credit memo by hand pass, and the failure appears only when a user cancels an invoice. The signal in a review is a posting-time error whose condition can be true for a credit memo and reads such an inherited header field.

See sample: [`posting-checks-must-accept-credit-memos-the-system-creates.bad.al`](posting-checks-must-accept-credit-memos-the-system-creates.bad.al).

## References

- [Correct Posted Sales Invoice, CreateCopyDocument and the cancel posting](https://github.com/microsoft/BCApps/blob/e98908c676e733b5519c84e3cb2eca62ae7aeb03/src/Layers/W1/BaseApp/Sales/History/CorrectPostedSalesInvoice.Codeunit.al).
- [Copy Document Mgt., SetPropertiesForCorrectiveCreditMemo](https://github.com/microsoft/BCApps/blob/e98908c676e733b5519c84e3cb2eca62ae7aeb03/src/Layers/W1/BaseApp/Utilities/CopyDocumentMgt.Codeunit.al).
- [Sales-Post, CheckSalesDocument](https://github.com/microsoft/BCApps/blob/e98908c676e733b5519c84e3cb2eca62ae7aeb03/src/Layers/W1/BaseApp/Sales/Posting/SalesPost.Codeunit.al).
