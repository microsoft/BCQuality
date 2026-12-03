codeunit 50300 "Discount Api Good"
{
    // Published contract — signature kept exactly as it shipped.
    procedure CalculateDiscount(Amount: Decimal): Decimal
    begin
        exit(Amount * 0.05);
    end;

    // New capability uses a separate procedure, preserving existing callers.
    // Naming a previously unnamed return value is also safe.
    procedure CalculateDiscountWithRate(Amount: Decimal; Rate: Decimal) Discount: Decimal
    begin
        Discount := Amount * Rate;
    end;
}

codeunit 50301 "Ledger Entry Api Good"
{
    // Keep the published Integer return contract.
    procedure GetNextEntryNo(LastEntryNo: Integer): Integer
    begin
        exit(LastEntryNo + 1);
    end;

    // A new API carries the larger range without changing the published return.
    procedure GetNextEntryNoBigInteger(LastEntryNo: BigInteger): BigInteger
    var
        NextEntryNo: BigInteger;
    begin
        NextEntryNo := LastEntryNo + 1;
        exit(NextEntryNo);
    end;

    // Runtime 18.0+ supports parameter widening with the existing var modifier.
    // Integer callers must still handle overflow when using the larger range.
    procedure AdvanceEntryNo(var EntryNo: BigInteger)
    begin
        EntryNo += 1;
    end;
}
