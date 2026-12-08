// Demonstration only; independently authored, not copied from BaseApp.
// Rejects a payment method on every credit document, including the credit memo that Cancel creates and posts in one step.
codeunit 50165 "Export Payment Rules"
{
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post", 'OnAfterCheckSalesDoc', '', false, false)]
    local procedure CheckPaymentMethodOnCreditDocument(var SalesHeader: Record "Sales Header")
    var
        PaymentMethod: Record "Payment Method";
    begin
        if not (SalesHeader."Document Type" in [SalesHeader."Document Type"::"Credit Memo", SalesHeader."Document Type"::"Return Order"]) then
            exit;
        if not PaymentMethod.Get(SalesHeader."Payment Method Code") then
            exit;

        // The value was inherited from the posted invoice or the customer; the user cannot change it before Cancel posts.
        if PaymentMethod."Direct Debit" then
            Error(DirectDebitOnCreditMemoErr, PaymentMethod.Code);
    end;

    var
        DirectDebitOnCreditMemoErr: Label 'Payment method %1 (direct debit) cannot be used on a credit memo.', Comment = '%1 = Payment method code';
}
