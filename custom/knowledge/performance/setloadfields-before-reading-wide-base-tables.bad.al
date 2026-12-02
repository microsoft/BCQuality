codeunit 50231 "Perf Sample Wide Read Bad"
{
    procedure GetCustomerCreditLimit(CustomerNo: Code[20]): Decimal
    var
        Customer: Record Customer;
    begin
        // Reads every Customer column (and every table extension) to use one field.
        if Customer.Get(CustomerNo) then
            exit(Customer."Credit Limit (LCY)");
    end;

    procedure SumOpenOutstandingQty(DocumentNo: Code[20]) Total: Decimal
    var
        SalesLine: Record "Sales Line";
    begin
        SalesLine.SetRange("Document Type", SalesLine."Document Type"::Order);
        SalesLine.SetRange("Document No.", DocumentNo);
        if SalesLine.FindSet() then
            repeat
                Total += SalesLine."Outstanding Quantity";
            until SalesLine.Next() = 0;
    end;

    procedure GetItemBaseUnit(ItemNo: Code[20]): Code[10]
    var
        Item: Record Item;
    begin
        Item.SetRange("No.", ItemNo);
        if Item.FindFirst() then
            exit(Item."Base Unit of Measure");
    end;
}
