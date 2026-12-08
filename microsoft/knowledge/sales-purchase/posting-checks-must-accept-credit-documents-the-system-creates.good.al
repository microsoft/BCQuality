// Demonstration only; independently authored, not copied from BaseApp.
// The payment method stays on the document; the export derives the code that is valid for the document kind.
// Assumes a Payment Method extension with "Export Code" and a Sales Header extension with "Direct Debit Mandate ID".
codeunit 50165 "Export Payment Rules"
{
    procedure GetExportPaymentCode(PaymentMethodCode: Code[10]; IsCreditDocument: Boolean): Code[3]
    var
        PaymentMethod: Record "Payment Method";
    begin
        if not PaymentMethod.Get(PaymentMethodCode) then
            exit(CreditTransferCodeTok);

        // A credit document has no mandate: an inherited direct debit method is exported as a credit transfer.
        if IsCreditDocument and PaymentMethod."Direct Debit" then
            exit(CreditTransferCodeTok);

        exit(CopyStr(PaymentMethod."Export Code", 1, 3));
    end;

    // Still an error, but only for what the user can fix on an invoice before posting.
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post", 'OnAfterCheckSalesDoc', '', false, false)]
    local procedure CheckInvoiceMandate(var SalesHeader: Record "Sales Header")
    begin
        if SalesHeader."Document Type" in [SalesHeader."Document Type"::Invoice, SalesHeader."Document Type"::Order] then
            if GetExportPaymentCode(SalesHeader."Payment Method Code", false) = DirectDebitCodeTok then
                SalesHeader.TestField("Direct Debit Mandate ID");
    end;

    var
        CreditTransferCodeTok: Label '58', Locked = true;
        DirectDebitCodeTok: Label '59', Locked = true;
}
