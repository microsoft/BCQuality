codeunit 50101 "Customer Display Good"
{
    // In this deployment the partner lookup is only an eligibility check.
    // The calling portal is entitled to current-company names only.
    procedure LookupName(PartnerCompany: Text[30]; EligibilityNo: Code[20]; DisplayNo: Code[20]): Text[100]
    var
        Customer: Record Customer;
    begin
        Customer.ChangeCompany(PartnerCompany);
        if not Customer.Get(EligibilityNo) then
            exit('');

        Customer.Reset();
        Customer.ChangeCompany();
        if Customer.Get(DisplayNo) then
            exit(Customer.Name);
        exit('');
    end;
}
