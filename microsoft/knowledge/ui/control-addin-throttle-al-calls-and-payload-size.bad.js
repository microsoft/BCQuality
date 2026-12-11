function startSendingRows(rows) {
    window.setInterval(() => {
        Microsoft.Dynamics.NAV.InvokeExtensibilityMethod(
            "StoreRows",
            [JSON.stringify(rows)],
            false);
    }, 100);
}

// Independent scenario: a small payload can still flood the channel.
function startDemoBannerPolling() {
    window.setInterval(() => {
        Microsoft.Dynamics.NAV.InvokeExtensibilityMethod("Tick", []);
    }, 5000);
}

// Reinitialization adds another interval; neither waits for the previous call.
startDemoBannerPolling();
startDemoBannerPolling();
