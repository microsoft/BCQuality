// Demonstration only; independently authored, not copied from BaseApp.
tableextension 50184 "TS Line Site Code" extends "Time Sheet Line"
{
    fields
    {
        field(50185; "Site Code"; Code[20])
        {
            Caption = 'Site Code';
            DataClassification = CustomerContent;
        }
    }
}

tableextension 50187 "TS Line Arch. Site (Bad)" extends "Time Sheet Line Archive"
{
    fields
    {
        field(50187; "Archived Site Code"; Code[20])
        {
            Caption = 'Archived Site Code';
            DataClassification = CustomerContent;
        }
    }
}
