codeunit 50278 "Export Trace Bad"
{
    procedure LogDeferredExport()
    begin
        Session.LogMessage(
            'QS0042',
            'Export deferred',
            Verbosity::Warning,
            DataClassification::SystemMetadata,
            TelemetryScope::ExtensionPublisher,
            'Stage', 'Dispatch');
    end;

    procedure DeferredExportQuery(): Text
    begin
        exit('traces | where customDimensions.eventId == ''QS0042''');
    end;
}
