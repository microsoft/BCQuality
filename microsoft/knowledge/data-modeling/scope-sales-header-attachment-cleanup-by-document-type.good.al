// Demonstration only; do not run against live attachments.
codeunit 50681 "Sales Attach Cleanup Good"
{
    procedure DeleteAttachmentsForSalesHeader(SalesHeader: Record "Sales Header")
    var
        DocumentAttachmentMgmt: Codeunit "Document Attachment Mgmt";
        SalesHeaderRef: RecordRef;
    begin
        SalesHeaderRef.GetTable(SalesHeader);
        DocumentAttachmentMgmt.DeleteAttachedDocuments(SalesHeaderRef);
    end;
}
