using Microsoft.Purchases.Document;
using System.Automation;

codeunit 50181 "Purchase Workflow Install"
{
    Subtype = Install;

    trigger OnInstallAppPerCompany()
    var
        WorkflowEventHandling: Codeunit "Workflow Event Handling";
    begin
        WorkflowEventHandling.AddEventToLibrary(PurchaseApprovalEventCodeLbl, Database::"Purchase Header", PurchaseApprovalEventDescription, 0, false);
    end;

    var
        PurchaseApprovalEventCodeLbl: Label 'SAMPLEPURCHASEAPPROVALREQUEST', Locked = true;
        PurchaseApprovalEventDescription: Label 'A purchase approval is requested.';
}

codeunit 50182 "Purchase Workflow Registration"
{
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Workflow Response Handling", 'OnAddWorkflowResponsesToLibrary', '', false, false)]
    local procedure RegisterPurchaseResponsePredecessor()
    var
        WorkflowResponseHandling: Codeunit "Workflow Response Handling";
    begin
        WorkflowResponseHandling.AddResponsePredecessor(WorkflowResponseHandling.CreateApprovalRequestsCode(), PurchaseApprovalEventCodeLbl);
    end;

    var
        PurchaseApprovalEventCodeLbl: Label 'SAMPLEPURCHASEAPPROVALREQUEST', Locked = true;
}
