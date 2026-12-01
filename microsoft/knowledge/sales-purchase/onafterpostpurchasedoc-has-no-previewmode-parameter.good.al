// Demonstration only; independently authored, not copied from BaseApp.
// Detects preview through Gen. Jnl.-Post Preview and records an outbox row for a recurring job.
table 50160 "Supplier Notice Outbox"
{
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Entry No."; Integer)
        {
            AutoIncrement = true;
        }
        field(2; "Purch. Invoice No."; Code[20])
        {
        }
    }

    keys
    {
        key(PK; "Entry No.")
        {
            Clustered = true;
        }
    }
}

codeunit 50160 "Supplier Notice Scheduler"
{
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", 'OnAfterPostPurchaseDoc', '', false, false)]
    local procedure QueueSupplierNotice(PurchInvHdrNo: Code[20])
    var
        SupplierNoticeOutbox: Record "Supplier Notice Outbox";
        GenJnlPostPreview: Codeunit "Gen. Jnl.-Post Preview";
    begin
        if GenJnlPostPreview.IsActive() then
            exit;
        if PurchInvHdrNo = '' then
            exit;

        SupplierNoticeOutbox.Init();
        SupplierNoticeOutbox."Purch. Invoice No." := PurchInvHdrNo;
        SupplierNoticeOutbox.Insert();
    end;
}
