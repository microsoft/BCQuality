enumextension 50180 "Delivery Event Category" extends EventCategory
{
    value(50180; "Delivery Demo")
    {
        Caption = 'Delivery Demo';
    }
}

codeunit 50180 "Delivery Processing"
{
    procedure CompleteDelivery(var Delivery: Record "Delivery Demo")
    begin
        Delivery.Processed := true;
        Delivery.Modify(true);
        if Delivery."Failure Reason" <> '' then begin
            DeliveryFailed(Delivery."No.", Delivery."Failure Reason");
            Error(FailureReportedErr, Delivery."No.");
        end;
    end;

    [ExternalBusinessEvent('deliveryFailed', 'Delivery failed', 'A delivery failed.', EventCategory::"Delivery Demo")]
    procedure DeliveryFailed(DeliveryNo: Code[20]; Reason: Text[100])
    begin
    end;

    var
        FailureReportedErr: Label 'Delivery %1 failed and the external system has been notified.', Comment = '%1 = delivery number';
}

table 50180 "Delivery Demo"
{
    DataClassification = CustomerContent;

    fields
    {
        field(1; "No."; Code[20]) { }
        field(2; Processed; Boolean) { }
        field(3; "Failure Reason"; Text[100]) { }
    }

    keys
    {
        key(PK; "No.") { Clustered = true; }
    }
}
