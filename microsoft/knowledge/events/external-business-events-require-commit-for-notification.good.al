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
        Delivery.TestField("Failure Reason", '');
        Delivery.Processed := true;
        Delivery.Modify(true);
        DeliveryCompleted(Delivery."No.");
    end;

    [ExternalBusinessEvent('deliveryCompleted', 'Delivery completed', 'A delivery was completed.', EventCategory::"Delivery Demo")]
    procedure DeliveryCompleted(DeliveryNo: Code[20])
    begin
    end;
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
