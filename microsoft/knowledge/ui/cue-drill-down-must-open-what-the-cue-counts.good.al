table 50232 "UI Sample Order Cue Matched"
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

page 50233 "UI Sample Order Cues Matched"
{
    PageType = CardPart;
    SourceTable = "UI Sample Order Cue Matched";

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
                    // No OnDrillDown trigger: the list opens with the same conditions as the CalcFormula, so it matches the count.
                    DrillDownPageId = "Sales Order List";
                }
            }
        }
    }
}
