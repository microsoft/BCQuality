// Demonstration only; do not run against live attachments.
codeunit 50680 "Sales Attach Cleanup Bad"
{
    procedure DeleteAttachmentsForSalesHeader(SalesHeader: Record "Sales Header")
    var
        DocumentAttachment: Record "Document Attachment";
    begin
        DocumentAttachment.SetRange("Table ID", Database::"Sales Header");
        DocumentAttachment.SetRange("No.", SalesHeader."No.");
        DocumentAttachment.DeleteAll(true);
    end;
}
