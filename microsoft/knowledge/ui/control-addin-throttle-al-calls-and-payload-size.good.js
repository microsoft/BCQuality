const pendingChunks = [];
let callInProgress = false;
let transferHalted = false;

function sendRows(rows, maxArgumentsBytes) {
    if (transferHalted)
        throw new Error("Retry or discard the failed chunk before sending more rows.");

    const encoder = new TextEncoder();
    const chunks = [];
    let chunk = [];
    const argumentBytes = (payload) =>
        encoder.encode(JSON.stringify([payload])).length;

    for (const row of rows) {
        if (argumentBytes(JSON.stringify([row])) > maxArgumentsBytes)
            throw new Error("A row exceeds the configured payload limit.");

        const candidate = JSON.stringify([...chunk, row]);

        if (argumentBytes(candidate) <= maxArgumentsBytes) {
            chunk.push(row);
            continue;
        }

        chunks.push(JSON.stringify(chunk));
        chunk = [row];
    }

    if (chunk.length > 0)
        chunks.push(JSON.stringify(chunk));

    pendingChunks.push(...chunks);
    sendNextChunk();
}

function sendNextChunk() {
    if (callInProgress || pendingChunks.length === 0)
        return;

    callInProgress = true;
    const payload = pendingChunks[0];
    Microsoft.Dynamics.NAV.InvokeExtensibilityMethod(
        "StoreRows",
        [payload],
        false,
        () => {
            pendingChunks.shift();
            callInProgress = false;
            sendNextChunk();
        },
        () => {
            callInProgress = false;
            transferHalted = true;
            showTransferError();
        });
}

function retryFailedChunk() {
    if (!transferHalted)
        return;

    transferHalted = false;
    sendNextChunk();
}

function discardFailedChunk() {
    if (!transferHalted)
        return;

    pendingChunks.shift();
    transferHalted = false;
    sendNextChunk();
}

// Independent scenario: start after the add-in's Ready handshake has completed.
// Tick must be a nonessential, repeat-safe refresh, not a business mutation.
// Delay values are illustrative; each add-in instance has its own traffic.
function startDemoBannerPolling() {
    if (window.demoBannerPolling)
        return window.demoBannerPolling;

    const baseDelay = 5000;
    const maxDelay = 30000;
    let delay = baseDelay;
    let timer = null;
    let inFlight = false;
    let stopped = false;

    function schedule() {
        if (!stopped && !inFlight && timer === null)
            timer = window.setTimeout(tick, delay);
    }

    function tick() {
        timer = null;
        if (stopped || inFlight)
            return;
        if (document.hidden) {
            schedule();
            return;
        }

        inFlight = true;
        Microsoft.Dynamics.NAV.InvokeExtensibilityMethod(
            "Tick", [], false,
            () => complete(true),
            () => complete(false));
    }

    function complete(succeeded) {
        inFlight = false;
        delay = succeeded ? baseDelay : Math.min(delay * 2, maxDelay);
        schedule();
        releaseStoppedLoop();
    }

    function releaseStoppedLoop() {
        // A replacement must wait until an already-sent invocation completes.
        if (stopped && !inFlight && window.demoBannerPolling === controller)
            delete window.demoBannerPolling;
    }

    function stop() {
        stopped = true;
        if (timer !== null) {
            window.clearTimeout(timer);
            timer = null;
        }
        window.removeEventListener("pagehide", stop);
        releaseStoppedLoop();
    }

    // Call stop explicitly if the component is disposed without a pagehide event.
    const controller = { stop };
    window.demoBannerPolling = controller;
    window.addEventListener("pagehide", stop);
    schedule();
    return controller;
}
