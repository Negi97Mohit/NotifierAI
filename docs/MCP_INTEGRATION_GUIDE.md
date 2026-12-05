# MCP Integration Guide

NotifierAI uses the **Model Context Protocol (MCP)** as its primary cross-service integration mechanism. No Claude API key is required to connect to MCP servers, inspect schemas, or execute tools.

## Supported Transports

1. **Streamable HTTP (`2025-03-26` / `2025-06-18`)**
   - Single HTTP endpoint (e.g. `https://your-server.example.com/mcp` or `http://localhost:8787/mcp`).
   - Sends JSON-RPC 2.0 `POST` requests with:
     - `Content-Type: application/json`
     - `Accept: application/json, text/event-stream`
     - `MCP-Protocol-Version: 2025-03-26`
     - `Mcp-Session-Id` (captured from `initialize` response and sent on subsequent calls; terminated via `DELETE` on disconnect).
   - Supports both direct `application/json` responses and `text/event-stream` (SSE) single-request streams.
2. **Built-in Demo MCP Server (`LocalDemoMCPTransport`)**
   - Pre-seeded on first launch (`local://demo.notifierai.mcp`).
   - Implements the exact same JSON-RPC 2.0 `initialize` → `notifications/initialized` → `tools/list` → `tools/call` lifecycle in-process with 4 deterministic tools (`track_shipment`, `lookup_flight_status`, `parse_payment_receipt`, `audit_subscription`).

## Authentication

Secrets are never stored in SwiftData or `UserDefaults`. They are saved in the iOS Keychain under `com.notifierai.app.credentials`:
- **None**
- **Bearer Token** (`Authorization: Bearer <token>`)
- **API Key Header** (custom header name such as `X-API-Key`)

## Testing Against the Included Local HTTP Test Server

A zero-dependency Node.js Streamable HTTP MCP server is included at `tools/mock-mcp-server/server.mjs`.

1. On your development machine, start the test server:
   ```bash
   cd tools/mock-mcp-server
   node server.mjs
   ```
   Optionally require Bearer authentication:
   ```bash
   MCP_BEARER_TOKEN=dev-secret-token node server.mjs
   ```
2. In NotifierAI → **MCP** tab → **+**:
   - Transport: **Streamable HTTP**
   - Endpoint URL: `http://localhost:8787/mcp` (iOS Simulator) or `http://<your-mac-lan-ip>:8787/mcp` (physical iPhone on same Wi-Fi; `NSAllowsLocalNetworking` is enabled in `Info.plist`).
   - Connect and run `echo_notification_context` or `lookup_order_status`.
