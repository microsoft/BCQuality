table 50230 "UI Sample Order Cue"
{
    fields
    {
        field(1; "Primary Key"; Code[10]) { }
        field(2; "Open Orders"; Integer)
        {
            FieldClass = FlowField;
            CalcFormula = count("Sales Header" where("Document Type" = const(Order), Status = const(Open)));
            Editable = false;
        }
    }
    keys { key(PK; "Primary Key") { Clustered = true; } }
}

page 50231 "UI Sample Order Cues"
{
    PageType = CardPart;
    SourceTable = "UI Sample Order Cue";

    layout
    {
        area(Content)
        {
            cuegroup(Orders)
            {
                field("Open Orders"; Rec."Open Orders")
                {
                    ApplicationArea = All;
                    Caption = 'Open Orders';

                    trigger OnDrillDown()
                    var
                        SalesHeader: Record "Sales Header";
                    begin
                        // The count requires Status = Open; this list also shows released and pending orders.
                        SalesHeader.SetRange("Document Type", SalesHeader."Document Type"::Order);
                        Page.Run(Page::"Sales Order List", SalesHeader);
                    end;
                }
            }
        }
    }
}
