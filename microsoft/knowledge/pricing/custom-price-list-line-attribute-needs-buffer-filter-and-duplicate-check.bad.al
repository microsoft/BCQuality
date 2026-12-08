// Demonstration only; independently authored, not copied from BaseApp.
// SetRange removes every generic price list line (blank channel) from the calculation,
// and the channel is missing from the duplicate filters, so two channel prices for the
// same item are reported as duplicates when the price list is activated.
tableextension 50104 "Price List Line Channel" extends "Price List Line"
{
    fields
    {
        field(50104; "Sales Channel Code"; Code[10])
        {
            Caption = 'Sales Channel Code';
            DataClassification = CustomerContent;
        }
    }
}

tableextension 50105 "Price Wksh. Line Channel" extends "Price Worksheet Line"
{
    fields
    {
        field(50104; "Sales Channel Code"; Code[10])
        {
            Caption = 'Sales Channel Code';
            DataClassification = CustomerContent;
        }
    }
}

tableextension 50106 "Price Calc. Buffer Channel" extends "Price Calculation Buffer"
{
    fields
    {
        field(50104; "Sales Channel Code"; Code[10])
        {
            Caption = 'Sales Channel Code';
            DataClassification = SystemMetadata;
        }
    }
}

tableextension 50107 "Sales Line Channel" extends "Sales Line"
{
    fields
    {
        field(50104; "Sales Channel Code"; Code[10])
        {
            Caption = 'Sales Channel Code';
            DataClassification = CustomerContent;
        }
    }
}

codeunit 50104 "Sales Channel Pricing"
{
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales Line - Price", 'OnAfterFillBuffer', '', false, false)]
    local procedure FillChannel(var PriceCalculationBuffer: Record "Price Calculation Buffer"; SalesHeader: Record "Sales Header"; SalesLine: Record "Sales Line")
    begin
        PriceCalculationBuffer."Sales Channel Code" := SalesLine."Sales Channel Code";
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Price Calculation Buffer Mgt.", 'OnAfterSetFilters', '', false, false)]
    local procedure FilterChannel(var PriceListLine: Record "Price List Line"; AmountType: Enum "Price Amount Type"; var PriceCalculationBuffer: Record "Price Calculation Buffer"; ShowAll: Boolean)
    begin
        PriceListLine.SetRange("Sales Channel Code", PriceCalculationBuffer."Sales Channel Code");
    end;
}
