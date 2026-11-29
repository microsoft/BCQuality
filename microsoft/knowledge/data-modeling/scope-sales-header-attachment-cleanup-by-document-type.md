---
bc-version: [29]
domain: data-modeling
keywords: [document-attachment, sales-header, document-type, document-number, deleteall, attachment-cleanup]
technologies: [al]
countries: [w1]
application-area: [all]
---

# Scope sales header attachment cleanup by document type

## Description

In the BC 29 source, a `Sales Header` is identified by `Document Type` and `No.`, and its `Document Attachment` records carry the table ID, document number, and attachment document type. A quote and an order can therefore have the same number without being the same owner. Custom cleanup filtered only by table ID and number can delete both owners' attachments.

## Best Practice

For cleanup intended for one sales header, pass its `RecordRef` to `Document Attachment Mgmt`.`DeleteAttachedDocuments`, which applies the owner filters before deleting. If custom filtering is necessary, include the matching document type as well as the table ID and number, and retain any additional filters required by the actual operation and extensions. Do not assume the same dimensions identify every other table's attachments. Deletion can also affect external storage through installed extensions; verify that lifecycle separately.

See sample: [`scope-sales-header-attachment-cleanup-by-document-type.good.al`](scope-sales-header-attachment-cleanup-by-document-type.good.al).

## Anti Pattern

Custom code deletes `Document Attachment` records for one `Sales Header` using only `Table ID` and `No.`, without restricting `Document Type`. It can remove attachments for a different sales document with the same number. Do not flag a deliberately cross-type operation whose intended scope includes those documents, or code that already constrains the type.

See sample: [`scope-sales-header-attachment-cleanup-by-document-type.bad.al`](scope-sales-header-attachment-cleanup-by-document-type.bad.al).

## References

- [BCApps: Sales Header primary key](https://github.com/microsoft/BCApps/blob/748fdaa43f5b0b95f6f4add417882d0eecc4b812/src/Layers/W1/BaseApp/Sales/Document/SalesHeader.Table.al).
- [BCApps: attachment identity and initialization](https://github.com/microsoft/BCApps/blob/748fdaa43f5b0b95f6f4add417882d0eecc4b812/src/Layers/W1/BaseApp/Foundation/Attachment/DocumentAttachment.Table.al).
- [BCApps: attachment management and owner filters](https://github.com/microsoft/BCApps/blob/748fdaa43f5b0b95f6f4add417882d0eecc4b812/src/Layers/W1/BaseApp/Foundation/Attachment/DocumentAttachmentMgmt.Codeunit.al).
- [BCApps: external storage deletion subscriber](https://github.com/microsoft/BCApps/blob/748fdaa43f5b0b95f6f4add417882d0eecc4b812/src/Apps/W1/External%20Storage%20-%20Document%20Attachments/app/src/DocumentAttachmentIntegration/DAExternalStorageImpl.Codeunit.al).
- [External attachment storage](https://learn.microsoft.com/dynamics365/business-central/across-store-document-attachments-externally): files can be outside the database; do not assume record deletion and external file deletion have identical effects.
