// Demonstration only; independently authored, not copied from BaseApp.
// Assumes "Site Visit Code" Code[20] on Purchase Line, Job Planning Line, Job Journal Line and Job Ledger Entry.
codeunit 50175 "Site Visit Job Sources"
{
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Job Transfer Line", 'OnAfterFromPurchaseLineToJnlLine', '', false, false)]
    local procedure FromPurchaseLine(var JobJnlLine: Record "Job Journal Line"; PurchLine: Record "Purchase Line")
    begin
        JobJnlLine."Site Visit Code" := PurchLine."Site Visit Code";
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Job Transfer Line", 'OnAfterFromPlanningLineToJnlLine', '', false, false)]
    local procedure FromPlanningLine(var JobJournalLine: Record "Job Journal Line"; JobPlanningLine: Record "Job Planning Line")
    begin
        JobJournalLine."Site Visit Code" := JobPlanningLine."Site Visit Code";
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Job Transfer Line", 'OnAfterFromJnlLineToLedgEntry', '', false, false)]
    local procedure CopyToJobLedgerEntry(var JobLedgerEntry: Record "Job Ledger Entry"; JobJournalLine: Record "Job Journal Line")
    begin
        JobLedgerEntry."Site Visit Code" := JobJournalLine."Site Visit Code";
    end;
}
