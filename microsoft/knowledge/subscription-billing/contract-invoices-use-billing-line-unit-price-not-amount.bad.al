// Demonstration only; independently authored, not copied from BaseApp.
// Requires a dependency on "Subscription Billing" (Microsoft, 3099ffc7-4cf7-4df6-9b96-7e4bc2bb587c).
// Only Amount carries the surcharge. The proposal shows it, but the invoice line
// is built from Unit Price, so the customer is invoiced without the surcharge.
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
        BillingLine.Amount := Round(BillingLine.Amount * SurchargeFactor, Currency."Amount Rounding Precision");
    end;
}
