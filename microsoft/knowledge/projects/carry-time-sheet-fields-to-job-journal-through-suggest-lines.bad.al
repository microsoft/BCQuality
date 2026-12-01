// Demonstration only; independently authored, not copied from BaseApp.
tableextension 50180 "TS Line Activity Code" extends "Time Sheet Line"
{
    fields
    {
        field(50180; "Activity Code"; Code[20])
        {
            Caption = 'Activity Code';
            DataClassification = CustomerContent;
        }
    }
}

tableextension 50181 "Job Jnl. Line Activity Code" extends "Job Journal Line"
{
    fields
    {
        field(50180; "Activity Code"; Code[20])
        {
            Caption = 'Activity Code';
            DataClassification = CustomerContent;
        }
    }
}
