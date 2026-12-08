codeunit 50205 "Sec Sample Inherent Good"
{
    Permissions = tabledata "Sec Sample Lookup Setup" = r;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Sec Sample Lookup Setup", 'r', InherentPermissionsScope::Permissions)]
    procedure GetDisplayName(SetupCode: Code[20]): Text[100]
    var
        LookupSetup: Record "Sec Sample Lookup Setup";
    begin
        if LookupSetup.Get(SetupCode) then
            exit(LookupSetup."Display Name");
    end;
}

table 50205 "Sec Sample Lookup Setup"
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
