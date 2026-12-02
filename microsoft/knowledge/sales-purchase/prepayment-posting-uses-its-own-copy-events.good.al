// Demonstration only; independently authored, not copied from BaseApp.
tableextension 50140 "Sales Header Delivery Window" extends "Sales Header"
{
    fields
    {
        field(50100; "Delivery Window"; Code[20])
        {
            Caption = 'Delivery Window';
            DataClassification = CustomerContent;
        }
    }
}

tableextension 50141 "Gen. Jnl. Line Delivery Window" extends "Gen. Journal Line"
{
    fields
    {
        field(50100; "Delivery Window"; Code[20])
        {
            Caption = 'Delivery Window';
            DataClassification = CustomerContent;
        }
    }
}

tableextension 50142 "Cust. Ledg. Delivery Window" extends "Cust. Ledger Entry"
{
    fields
    {
        field(50100; "Delivery Window"; Code[20])
        {
            Caption = 'Delivery Window';
            DataClassification = CustomerContent;
        }
    }
}

tableextension 50143 "Sales Line Project Ref." extends "Sales Line"
{
    fields
    {
        field(50140; "Project Ref."; Code[20])
        {
            Caption = 'Project Ref.';
            DataClassification = CustomerContent;
        }
    }
}

tableextension 50144 "Prepmt. Buffer Project Ref." extends "Prepayment Inv. Line Buffer"
{
    fields
    {
        field(50140; "Project Ref."; Code[20])
        {
            Caption = 'Project Ref.';
            DataClassification = CustomerContent;
        }
    }
}

tableextension 50145 "Sales Inv. Line Project Ref." extends "Sales Invoice Line"
{
    fields
    {
        field(50140; "Project Ref."; Code[20])
        {
            Caption = 'Project Ref.';
            DataClassification = CustomerContent;
        }
    }
}

codeunit 50140 "Prepayment Field Flow"
{
    [EventSubscriber(ObjectType::Table, Database::"Gen. Journal Line", 'OnAfterCopyGenJnlLineFromSalesHeaderPrepmtPost', '', false, false)]
    local procedure HeaderToCustomerJnlLine(SalesHeader: Record "Sales Header"; var GenJournalLine: Record "Gen. Journal Line")
    begin
        GenJournalLine."Delivery Window" := SalesHeader."Delivery Window";
    end;

    [EventSubscriber(ObjectType::Table, Database::"Cust. Ledger Entry", 'OnAfterCopyCustLedgerEntryFromGenJnlLine', '', false, false)]
    local procedure CopyToCustomerEntry(var CustLedgerEntry: Record "Cust. Ledger Entry"; GenJournalLine: Record "Gen. Journal Line")
    begin
        CustLedgerEntry."Delivery Window" := GenJournalLine."Delivery Window";
    end;

    [EventSubscriber(ObjectType::Table, Database::"Prepayment Inv. Line Buffer", 'OnAfterCopyFromSalesLine', '', false, false)]
    local procedure LineToBuffer(var PrepaymentInvLineBuffer: Record "Prepayment Inv. Line Buffer"; SalesLine: Record "Sales Line")
    begin
        PrepaymentInvLineBuffer."Project Ref." := SalesLine."Project Ref.";
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post Prepayments", 'OnBeforeSalesInvLineInsert', '', false, false)]
    local procedure BufferToPostedLine(var SalesInvLine: Record "Sales Invoice Line"; PrepmtInvLineBuffer: Record "Prepayment Inv. Line Buffer")
    begin
        SalesInvLine."Project Ref." := PrepmtInvLineBuffer."Project Ref.";
    end;
}
