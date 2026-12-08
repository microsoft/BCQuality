// Demonstration only; independently authored, not copied from BaseApp.
// Adds "By Freight Factor" to the purchase item charge suggestion menu and handles only that caption.
// Assumes an Item table extension with a Decimal field "Freight Factor".
codeunit 50175 "Freight Factor Item Charge"
{
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Item Charge Assgnt. (Purch.)", 'OnBeforeShowSuggestItemChargeAssignStrMenu', '', false, false)]
    local procedure AddMenuOption(var SuggestItemChargeMenuTxt: Text)
    begin
        if SuggestItemChargeMenuTxt <> '' then
            SuggestItemChargeMenuTxt += ',' + ByFreightFactorTxt;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Item Charge Assgnt. (Purch.)", 'OnAssignItemCharges', '', false, false)]
    local procedure AssignByFreightFactor(SelectionTxt: Text; var ItemChargeAssignmentPurch: Record "Item Charge Assignment (Purch)"; Currency: Record Currency; TotalQtyToAssign: Decimal; TotalAmtToAssign: Decimal; var ItemChargesAssigned: Boolean)
    var
        Item: Record Item;
        RemainingFactor: Decimal;
        RemainingQty: Decimal;
        RemainingAmount: Decimal;
        Factor: Decimal;
    begin
        if SelectionTxt <> ByFreightFactorTxt then
            exit;

        if ItemChargeAssignmentPurch.FindSet() then
            repeat
                RemainingFactor += GetEligibleFactor(ItemChargeAssignmentPurch, Item);
            until ItemChargeAssignmentPurch.Next() = 0;
        if RemainingFactor = 0 then
            Error(NoEligibleFactorErr);

        RemainingQty := TotalQtyToAssign;
        RemainingAmount := TotalAmtToAssign;
        if ItemChargeAssignmentPurch.FindSet(true) then
            repeat
                Factor := GetEligibleFactor(ItemChargeAssignmentPurch, Item);
                if Factor > 0 then begin
                    if Factor = RemainingFactor then begin
                        ItemChargeAssignmentPurch."Qty. to Assign" := RemainingQty;
                        ItemChargeAssignmentPurch."Amount to Assign" := RemainingAmount;
                    end else begin
                        ItemChargeAssignmentPurch."Qty. to Assign" := Round(RemainingQty * Factor / RemainingFactor, 0.00001);
                        ItemChargeAssignmentPurch."Amount to Assign" :=
                            Round(RemainingAmount * Factor / RemainingFactor, Currency."Amount Rounding Precision");
                    end;
                    ItemChargeAssignmentPurch."Qty. to Handle" := ItemChargeAssignmentPurch."Qty. to Assign";
                    ItemChargeAssignmentPurch."Amount to Handle" := ItemChargeAssignmentPurch."Amount to Assign";
                    RemainingQty -= ItemChargeAssignmentPurch."Qty. to Assign";
                    RemainingAmount -= ItemChargeAssignmentPurch."Amount to Assign";
                    RemainingFactor -= Factor;
                    ItemChargeAssignmentPurch.Modify();
                end;
            until ItemChargeAssignmentPurch.Next() = 0;
        if (RemainingFactor <> 0) or (RemainingQty <> 0) or (RemainingAmount <> 0) then
            Error(IncompleteDistributionErr);
        ItemChargesAssigned := true;
    end;

    local procedure GetEligibleFactor(Assignment: Record "Item Charge Assignment (Purch)"; var Item: Record Item): Decimal
    begin
        if Assignment.PurchLineInvoiced() then
            exit(0);
        Item.Get(Assignment."Item No.");
        if Item."Freight Factor" < 0 then
            Error(NegativeFactorErr, Item."No.");
        exit(Item."Freight Factor");
    end;

    var
        ByFreightFactorTxt: Label 'By Freight Factor';
        NoEligibleFactorErr: Label 'No eligible item charge assignment has a positive freight factor.';
        IncompleteDistributionErr: Label 'The item charge could not be fully distributed.';
        NegativeFactorErr: Label 'Item %1 has a negative freight factor.', Comment = '%1 = item number';
}
