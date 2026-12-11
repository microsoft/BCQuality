// Standalone AL illustration for a fixed-context CardPart, not a deployable app.
// The browser raises Ready after initialization, then Tick using serialized polling.
// The controladdin interface below keeps every AL dependency in this file.
page 50100 "Task Banner Demo"
{
    PageType = CardPart;
    Caption = 'Background task banner';

    layout
    {
        area(Content)
        {
            field(Snapshot; SnapshotText)
            {
                ApplicationArea = All;
                Caption = 'Snapshot';
                ToolTip = 'Specifies the latest background task result.';
                Editable = false;
            }
            usercontrol(Banner; "Task Banner Interface")
            {
                ApplicationArea = All;

                trigger Ready()
                begin
                    AddInReady := true;
                    TryRenderPending();
                end;

                trigger Tick()
                begin
                    TryRenderPending();
                end;
            }
        }
    }

    trigger OnAfterGetCurrRecord()
    var
        Parameters: Dictionary of [Text, Text];
    begin
        if TaskRequested then
            exit;
        CurrPage.EnqueueBackgroundTask(BannerTaskId, Codeunit::"Banner Snapshot Task", Parameters);
        TaskRequested := true;
    end;

    trigger OnPageBackgroundTaskCompleted(TaskId: Integer; Results: Dictionary of [Text, Text])
    begin
        if TaskId <> BannerTaskId then
            exit;
        if not Results.Get('Snapshot', SnapshotText) then
            exit;
        RenderPending := true;
        // Ready or Tick will consume this state from a client-originated event.
    end;

    local procedure TryRenderPending()
    begin
        if not AddInReady or not RenderPending then
            exit;
        CurrPage.Banner.Render(SnapshotText);
        RenderPending := false;
    end;

    var
        BannerTaskId: Integer;
        TaskRequested: Boolean;
        AddInReady: Boolean;
        RenderPending: Boolean;
        SnapshotText: Text;
}

controladdin "Task Banner Interface"
{
    event Ready();
    event Tick();
    procedure Render(Snapshot: Text);
}

codeunit 50100 "Banner Snapshot Task"
{
    trigger OnRun()
    var
        Results: Dictionary of [Text, Text];
    begin
        // A small read-only result stands in for the banner calculation.
        Results.Add('Snapshot', Format(CurrentDateTime()));
        Page.SetBackgroundTaskResult(Results);
    end;
}
