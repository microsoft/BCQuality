---
bc-version: [26..]
domain: e-documents
keywords: [onaftercreatepeppolxmldocument, onafterprocessincomingedocument, e-document-purchase-header, e-document-link, read-into-draft, istructuredformatreader, import-process, e-document-create-purch-doc]
technologies: [al]
countries: [w1]
application-area: [all]
---

# Carry custom fields through e-document export and import

## Description

**Export.** The format's `Create` gets the posted header and lines as temporary record refs. `"E-Doc. Mapping".MapRecord` fills them with `RecordRef.Copy`, so they also hold table extension fields. The value must already be on the posted table, for example on `Sales Invoice Header`; see mirror sales fields on every TransferFields target. The built-in `PEPPOL BIS 3.0` format is codeunit `"EDoc PEPPOL BIS 3.0"`. It builds the XML with the PEPPOL app's XMLports and then raises `OnAfterCreatePEPPOLXMLDocument`. That event passes the service, the E-Document, both record refs and the `Temp Blob`, so a subscriber can add an element to the finished XML.

**Import (BC29 and later for the staging extension shown here).** V2 import exists from BC26, but its `"E-Document Purchase Header"` and `"E-Document Purchase Line"` staging tables are public and extensible from BC29. Configure the service's `"Import Process"` to `Version 2.0` and verify the actual setting, especially on upgraded services that can still use V1. BC29 initializes the field to `Version 2.0` for new records; do not assume that default on BC26-28 or that it switches existing records. In V2 a reader, the `"E-Doc. Read into Draft"` value, fills the staging tables. The purchase-invoice finish step copies named staging fields into a new `Purchase Header`; it does not copy extension fields automatically. After a successful run, `"E-Doc. Import"` raises `OnAfterProcessIncomingEDocument` with the start and desired status. The created purchase header holds the E-Document's `SystemId` in `"E-Document Link"`.

The V1 events on `"E-Document Create Purch. Doc."`, such as `OnCreateNewPurchHdrOnBeforeRecRefInsert`, only run for a service set to `Version 1.0`. The same applies to the format's `GetCompleteInfoFromReceivedDocument`.

## Best Practice

For your own format, read the custom field from the `SourceDocumentHeader` record ref in `Create`. For PEPPOL, subscribe to `OnAfterCreatePEPPOLXMLDocument`. Read the field from the record ref and load the XML from the blob. For a UBL invoice, replace the existing `cbc:AccountingCost` if the custom field supplies the intended value. If it is absent, insert a single element before the first following sibling in the UBL sequence, not after the invoice lines. The example handles invoices, not credit notes; use the corresponding schema and namespaces for other document types.

For V2 import on BC29 and later, add the field to `"E-Document Purchase Header"` and to `Purchase Header`. Fill the staging field in your own `IStructuredFormatReader`, bound to a new `"E-Doc. Read into Draft"` value. Then subscribe to `OnAfterProcessIncomingEDocument`. When `DesiredEndState` is `Processed`, find the purchase header by `"E-Document Link"` and copy the value. If no header is linked, exit.

See the combined export/import sample (BC29 and later): [`carry-custom-fields-through-e-document-export-and-import.good.al`](carry-custom-fields-through-e-document-export-and-import.good.al).

## Anti Pattern

Use the V1 purchase-creation events for a service that runs the V2 import process. They never fire, so the field stays empty and no error shows it. Expecting Core to copy a staging extension field to `Purchase Header` because the names match fails for the same reason. Another mistake is to re-read the posted invoice by number in the PEPPOL subscriber instead of using the record ref. That bypasses the service's mapping rules.

See sample: [`carry-custom-fields-through-e-document-export-and-import.bad.al`](carry-custom-fields-through-e-document-export-and-import.bad.al).

## References

- [UBL 2.1 Invoice schema, element order and cardinality](https://docs.oasis-open.org/ubl/os-UBL-2.1/xsd/maindoc/UBL-Invoice-2.1.xsd).
- [EDoc PEPPOL BIS 3.0, Create and OnAfterCreatePEPPOLXMLDocument](https://github.com/microsoft/BCApps/blob/e98908c676e733b5519c84e3cb2eca62ae7aeb03/src/Apps/W1/EDocument/App/src/Format/EDocPEPPOLBIS30.Codeunit.al).
- [E-Doc. Create Purchase Invoice, CreatePurchaseInvoice](https://github.com/microsoft/BCApps/blob/e98908c676e733b5519c84e3cb2eca62ae7aeb03/src/Apps/W1/EDocument/App/src/Processing/Import/FinishDraft/EDocCreatePurchaseInvoice.Codeunit.al).
- [E-Doc. Import, OnAfterProcessIncomingEDocument](https://github.com/microsoft/BCApps/blob/e98908c676e733b5519c84e3cb2eca62ae7aeb03/src/Apps/W1/EDocument/App/src/Processing/EDocImport.Codeunit.al).
- [Import E-Document Process, V1 and V2 dispatch](https://github.com/microsoft/BCApps/blob/e98908c676e733b5519c84e3cb2eca62ae7aeb03/src/Apps/W1/EDocument/App/src/Processing/Import/ImportEDocumentProcess.Codeunit.al).
- [E-Document Service, Import Process](https://github.com/microsoft/BCApps/blob/e98908c676e733b5519c84e3cb2eca62ae7aeb03/src/Apps/W1/EDocument/App/src/Service/EDocumentService.Table.al).
- [E-Document Purchase Header](https://github.com/microsoft/BCApps/blob/e98908c676e733b5519c84e3cb2eca62ae7aeb03/src/Apps/W1/EDocument/App/src/Processing/Import/Purchase/EDocumentPurchaseHeader.Table.al).
