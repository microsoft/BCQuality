codeunit 50206 "Sec Sample Inherent Bad"
{
    [InherentPermissions(PermissionObjectType::TableData, Database::"Sec Sample Lookup Setup Bad", 'RIMD', InherentPermissionsScope::Permissions)]
    procedure GetDisplayName(SetupCode: Code[20]): Text[100]
    var
        LookupSetup: Record "Sec Sample Lookup Setup Bad";
    begin
        if LookupSetup.Get(SetupCode) then
            exit(LookupSetup."Display Name");
    end;
}

table 50206 "Sec Sample Lookup Setup Bad"
{
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Code"; Code[20]) { }
        field(2; "Display Name"; Text[100]) { }
    }

    keys
    {
        key(PK; "Code") { Clustered = true; }
    }
}
