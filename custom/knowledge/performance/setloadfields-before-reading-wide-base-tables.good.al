codeunit 50230 "Perf Sample Wide Read Good"
{
    procedure GetCustomerCreditLimit(CustomerNo: Code[20]): Decimal
    var
        Customer: Record Customer;
    begin
        Customer.SetLoadFields("Credit Limit (LCY)");
        if Customer.Get(CustomerNo) then
            exit(Customer."Credit Limit (LCY)");
    end;

    procedure SumOpenOutstandingQty(DocumentNo: Code[20]) Total: Decimal
    var
        SalesLine: Record "Sales Line";
    begin
        SalesLine.SetRange("Document Type", SalesLine."Document Type"::Order);
        SalesLine.SetRange("Document No.", DocumentNo);
        SalesLine.SetLoadFields("Outstanding Quantity");
        if SalesLine.FindSet() then
            repeat
                Total += SalesLine."Outstanding Quantity";
            until SalesLine.Next() = 0;
    end;

    procedure GetItemBaseUnit(ItemNo: Code[20]): Code[10]
    var
        Item: Record Item;
    begin
        Item.SetLoadFields("Base Unit of Measure");
        if Item.Get(ItemNo) then
            exit(Item."Base Unit of Measure");
    end;

    // Exempt: the record is renamed, so the platform needs the full row anyway.
    procedure RenumberCustomer(OldNo: Code[20]; NewNo: Code[20])
    var
        Customer: Record Customer;
    begin
        if Customer.Get(OldNo) then
            Customer.Rename(NewNo);
    end;
}
