table 50100 "Integration Log Entry"
{
    DataClassification = SystemMetadata;

    fields
    {
        field(1; "Entry No."; Integer) { }
        field(2; "Source Code"; Code[10]) { }
        field(3; Processed; Boolean) { }
    }

    keys
    {
        key(PK; "Entry No.") { Clustered = true; }
    }
}

codeunit 50100 "Integration Retention Filters"
{
    Access = Internal;

    // Called with an empty array by the table registration routine.
    procedure BuildPortalFilters(var Filters: JsonArray)
    var
        Entry: Record "Integration Log Entry";
        AllowedTables: Codeunit "Reten. Pol. Allowed Tables";
        Period: Enum "Retention Period Enum";
        EntryRef: RecordRef;
    begin
        Entry.SetRange("Source Code", 'PORTAL');
        Entry.SetRange(Processed, true);
        EntryRef.GetTable(Entry);
        AllowedTables.AddTableFilterToJsonArray(
            Filters, Period::"28 Days", Entry.FieldNo(SystemCreatedAt), true, true, EntryRef);
        EntryRef.Close();

        Entry.SetRange(Processed, false);
        EntryRef.GetTable(Entry);
        AllowedTables.AddTableFilterToJsonArray(
            Filters, Period::"Never Delete", Entry.FieldNo(SystemCreatedAt), true, false, EntryRef);
        EntryRef.Close();
    end;
}
