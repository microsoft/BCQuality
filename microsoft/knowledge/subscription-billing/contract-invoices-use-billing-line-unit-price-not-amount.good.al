// Demonstration only; independently authored, not copied from BaseApp.
// Requires a dependency on "Subscription Billing" (Microsoft, 3099ffc7-4cf7-4df6-9b96-7e4bc2bb587c).
// The surcharge goes into the unit price, which is what the invoice line is
// built from. Amount is then calculated again, so the proposal shows the same value.
tableextension 50140 "Energy Contract Line" extends "Cust. Sub. Contract Line"
{
    fields
    {
        field(50140; "Energy Surcharge %"; Decimal)
        {
            Caption = 'Energy Surcharge %';
            DataClassification = CustomerContent;
            DecimalPlaces = 0 : 5;
            MinValue = 0;
        }
    }
}

codeunit 50140 "Energy Surcharge Billing"
{
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Billing Proposal", OnBeforeInsertBillingLineUpdateBillingLine, '', false, false)]
    local procedure AddEnergySurcharge(var BillingLine: Record "Billing Line"; SubscriptionLine: Record "Subscription Line")
    var
        ContractLine: Record "Cust. Sub. Contract Line";
        Currency: Record Currency;
        LineAmount: Decimal;
        SurchargeFactor: Decimal;
    begin
        if SubscriptionLine.Partner <> SubscriptionLine.Partner::Customer then
            exit;
        if SubscriptionLine."Usage Based Billing" or SubscriptionLine.Discount then
            exit;
        ContractLine.SetLoadFields("Energy Surcharge %");
        if not ContractLine.Get(SubscriptionLine."Subscription Contract No.", SubscriptionLine."Subscription Contract Line No.") then
            exit;
        if ContractLine."Energy Surcharge %" = 0 then
            exit;

        SurchargeFactor := 1 + ContractLine."Energy Surcharge %" / 100;
        Currency.Initialize(SubscriptionLine."Currency Code");
        BillingLine."Unit Price" := Round(BillingLine."Unit Price" * SurchargeFactor, Currency."Unit-Amount Rounding Precision");
        LineAmount := BillingLine."Service Object Quantity" * BillingLine."Unit Price";
        LineAmount -= LineAmount * BillingLine."Discount %" / 100;
        BillingLine.Amount := Round(LineAmount, Currency."Amount Rounding Precision");
    end;
}
