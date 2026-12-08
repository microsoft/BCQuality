// Demonstration only; independently authored, not copied from BaseApp.
// Assumes field 50330 "Region Code" Code[10] on "Service Header" and "Service Ledger Entry".
// Covers the four paths used to create ledger entries from ordinary service documents.
codeunit 50330 "Service Region Posting"
{
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"ServLedgEntries-Post", 'OnBeforeServLedgerEntryInsert', '', false, false)]
    local procedure OnUsage(var ServiceLedgerEntry: Record "Service Ledger Entry"; ServiceHeader: Record "Service Header")
    begin
        ServiceLedgerEntry."Region Code" := ServiceHeader."Region Code";
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"ServLedgEntries-Post", 'OnBeforeServLedgerEntrySaleInsert', '', false, false)]
    local procedure OnSale(var ServiceLedgerEntry: Record "Service Ledger Entry"; ServiceHeader: Record "Service Header")
    begin
        ServiceLedgerEntry."Region Code" := ServiceHeader."Region Code";
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"ServLedgEntries-Post", 'OnInsertServLedgEntryCrMemoOnBeforeServLedgEntryInsert', '', false, false)]
    local procedure OnCreditMemo(var ServiceLedgerEntry: Record "Service Ledger Entry"; ServiceHeader: Record "Service Header")
    begin
        ServiceLedgerEntry."Region Code" := ServiceHeader."Region Code";
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"ServLedgEntries-Post", 'OnInsertServLedgerEntryCrMUsageOnBeforeServLedgEntryInsert', '', false, false)]
    local procedure OnCreditMemoUsage(var ServiceLedgerEntry: Record "Service Ledger Entry"; ServiceHeader: Record "Service Header")
    begin
        ServiceLedgerEntry."Region Code" := ServiceHeader."Region Code";
    end;
}
