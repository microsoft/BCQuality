codeunit 50100 "Purchase Invoice Import"
{
    Access = Internal;

    // The caller supplies a new invoice header without lines and both source values.
    procedure ApplyInvoiceHeader(var PurchHeader: Record "Purchase Header"; BuyFromNo: Code[20]; PayToNo: Code[20]; InvoiceCurrency: Code[10]; InvoicePricesInclVAT: Boolean)
    begin
        PurchHeader.TestField("Document Type", PurchHeader."Document Type"::Invoice);
        ApplyVendors(PurchHeader, BuyFromNo, PayToNo);
        PurchHeader.Validate("Currency Code", InvoiceCurrency);
        PurchHeader.Validate("Prices Including VAT", InvoicePricesInclVAT);
    end;

    local procedure ApplyVendors(var PurchHeader: Record "Purchase Header"; BuyFromNo: Code[20]; PayToNo: Code[20])
    begin
        PurchHeader.Validate("Buy-from Vendor No.", BuyFromNo);
        if (PayToNo <> '') and (PayToNo <> PurchHeader."Pay-to Vendor No.") then
            PurchHeader.Validate("Pay-to Vendor No.", PayToNo);
    end;
}
