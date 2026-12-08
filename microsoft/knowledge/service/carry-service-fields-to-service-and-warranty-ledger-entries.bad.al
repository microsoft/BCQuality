// Demonstration only; independently authored, not copied from BaseApp.
// Assumes field 50330 "Region Code" Code[10] on "Service Header" and "Service Ledger Entry".
// The requirement covers ordinary service documents, not contract-created entries.
codeunit 50330 "Service Region Posting"
{
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"ServLedgEntries-Post", 'OnBeforeServLedgerEntryInsert', '', false, false)]
    local procedure OnUsage(var ServiceLedgerEntry: Record "Service Ledger Entry"; ServiceHeader: Record "Service Header")
    begin
        ServiceLedgerEntry."Region Code" := ServiceHeader."Region Code";
    end;
}
