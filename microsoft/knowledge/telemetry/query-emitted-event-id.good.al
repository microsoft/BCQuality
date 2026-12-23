codeunit 50279 "Export Trace Good"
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
        exit('traces | where customDimensions.eventId == ''ALQS0042''');
    end;
}
