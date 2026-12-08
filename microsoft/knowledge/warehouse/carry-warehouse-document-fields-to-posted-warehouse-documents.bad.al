// Demonstration only; independently authored, not copied from BaseApp.
tableextension 50179 "Whse. Shpt. Hdr. Slot" extends "Warehouse Shipment Header"
{
    fields
    {
        field(50180; "Carrier Slot"; Code[20])
        {
            Caption = 'Carrier Slot';
            DataClassification = CustomerContent;
        }
    }
}

tableextension 50180 "Posted Whse. Shpt. Hdr. Slot" extends "Posted Whse. Shipment Header"
{
    fields
    {
        field(50180; "Carrier Slot"; Code[20])
        {
            Caption = 'Carrier Slot';
            DataClassification = CustomerContent;
            Editable = false;
        }
    }
}
