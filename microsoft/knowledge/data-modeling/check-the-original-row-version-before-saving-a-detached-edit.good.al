codeunit 50103 "Detached Edit Good"
{
    // Same company throughout. The caller has permission to edit this customer.
    // Policy: reject a save if another session updated the row since LoadName.
    var
        OriginalNo: Code[20];
        OriginalId: Guid;
        OriginalVersion: BigInteger;
        ChangedErr: Label 'The customer has changed. Reload the page.';

    procedure LoadName(CustomerNo: Code[20]): Text[100]
    var
        Customer: Record Customer;
    begin
        Customer.Get(CustomerNo);
        OriginalNo := Customer."No.";
        OriginalId := Customer.SystemId;
        OriginalVersion := Customer.SystemRowVersion;
        exit(Customer.Name);
    end;

    procedure SaveName(EditedName: Text[100])
    var
        Customer: Record Customer;
    begin
        Customer.ReadIsolation := IsolationLevel::UpdLock;
        if not Customer.Get(OriginalNo) then
            Error(ChangedErr);
        if (Customer.SystemId <> OriginalId) or (Customer.SystemRowVersion <> OriginalVersion) then
            Error(ChangedErr);
        Customer.Validate(Name, EditedName);
        Customer.Modify(true);
    end;
}
