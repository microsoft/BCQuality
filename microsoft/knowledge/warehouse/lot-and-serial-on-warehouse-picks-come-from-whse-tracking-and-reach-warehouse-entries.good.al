// Demonstration only; independently authored, not copied from BaseApp.
// Sets a scanned lot on a pick and reads lot stock per bin from warehouse data.
codeunit 50151 "Pick Lot Scanning"
{
    procedure AssignLotToPickLine(var TakeLine: Record "Warehouse Activity Line"; LotNo: Code[50])
    var
        PlaceLine: Record "Warehouse Activity Line";
    begin
        TakeLine.TestField("Activity Type", TakeLine."Activity Type"::Pick);
        TakeLine.TestField("Action Type", TakeLine."Action Type"::Take);
        if QtyInBinForLot(TakeLine, LotNo) < TakeLine."Qty. to Handle (Base)" then
            Error(LotNotInBinErr, LotNo, TakeLine."Bin Code");

        PlaceLine.SetRange("Activity Type", TakeLine."Activity Type");
        PlaceLine.SetRange("No.", TakeLine."No.");
        PlaceLine.SetRange("Action Type", PlaceLine."Action Type"::Place);
        PlaceLine.SetRange("Source Type", TakeLine."Source Type");
        PlaceLine.SetRange("Source Subtype", TakeLine."Source Subtype");
        PlaceLine.SetRange("Source No.", TakeLine."Source No.");
        PlaceLine.SetRange("Source Line No.", TakeLine."Source Line No.");
        PlaceLine.SetRange("Source Subline No.", TakeLine."Source Subline No.");
        PlaceLine.SetRange("Whse. Document Type", TakeLine."Whse. Document Type");
        PlaceLine.SetRange("Whse. Document No.", TakeLine."Whse. Document No.");
        PlaceLine.SetRange("Whse. Document Line No.", TakeLine."Whse. Document Line No.");
        PlaceLine.SetRange("Breakbulk No.", TakeLine."Breakbulk No.");
        PlaceLine.SetRange("Item No.", TakeLine."Item No.");
        PlaceLine.SetRange("Variant Code", TakeLine."Variant Code");
        PlaceLine.SetRange("Qty. (Base)", TakeLine."Qty. (Base)");
        PlaceLine.SetRange("Lot No.", TakeLine."Lot No.");
        PlaceLine.SetRange("Serial No.", TakeLine."Serial No.");
        PlaceLine.SetRange("Package No.", TakeLine."Package No.");
        PlaceLine.LockTable();
        if not PlaceLine.FindFirst() then
            Error(MissingPlaceLineErr, TakeLine."No.", TakeLine."Line No.");
        if PlaceLine.Count() <> 1 then
            Error(AmbiguousPlaceLineErr, TakeLine."No.", TakeLine."Line No.");

        TakeLine.Validate("Lot No.", LotNo);
        PlaceLine.Validate("Lot No.", LotNo);
        TakeLine.Modify(true);
        PlaceLine.Modify(true);
    end;

    local procedure QtyInBinForLot(TakeLine: Record "Warehouse Activity Line"; LotNo: Code[50]): Decimal
    var
        BinContent: Record "Bin Content";
    begin
        if not BinContent.Get(
            TakeLine."Location Code", TakeLine."Bin Code", TakeLine."Item No.", TakeLine."Variant Code", TakeLine."Unit of Measure Code")
        then
            exit(0);
        BinContent.SetRange("Lot No. Filter", LotNo);
        BinContent.CalcFields("Quantity (Base)");
        exit(BinContent."Quantity (Base)");
    end;

    var
        LotNotInBinErr: Label 'Lot %1 does not have enough quantity in bin %2.', Comment = '%1 = lot number, %2 = bin code';
        MissingPlaceLineErr: Label 'No matching place line was found for pick %1, take line %2.', Comment = '%1 = pick number, %2 = line number';
        AmbiguousPlaceLineErr: Label 'More than one place line matches pick %1, take line %2.', Comment = '%1 = pick number, %2 = line number';
}
