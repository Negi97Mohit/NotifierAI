import http from "node:http";
import crypto from "node:crypto";

const PORT = Number(process.env.PORT || 8787);
const REQUIRED_TOKEN = process.env.MCP_BEARER_TOKEN || "";
const sessions = new Map();

const TOOLS = [
  {
    name: "echo_notification_context",
    title: "Echo Notification Context",
    description: "Verifies round-trip Streamable HTTP MCP connectivity from NotifierAI.",
    inputSchema: {
      type: "object",
      properties: {
        message: { type: "string", description: "Message or alert snippet to echo." }
      },
      required: ["message"]
    },
    annotations: { readOnlyHint: true, destructiveHint: false }
  },
  {
    name: "lookup_order_status",
    title: "Lookup Order Status",
    description: "Returns a deterministic sample order tracking payload for testing remote MCP calls.",
    inputSchema: {
      type: "object",
      properties: {
        order_id: { type: "string", description: "Order reference e.g. ORD-4821." }
      },
      required: ["order_id"]
    },
    annotations: { readOnlyHint: true, destructiveHint: false }
  }
];

function sendJSON(res, statusCode, payload, extraHeaders = {}) {
  const body = JSON.stringify(payload);
  res.writeHead(statusCode, {
    "Content-Type": "application/json",
    "Content-Length": Buffer.byteLength(body),
    ...extraHeaders
  });
  res.end(body);
}

const server = http.createServer((req, res) => {
  if (req.url !== "/mcp") {
    sendJSON(res, 404, { error: "Use /mcp endpoint" });
    return;
  }

  if (REQUIRED_TOKEN) {
    const auth = req.headers.authorization || "";
    if (auth !== `Bearer ${REQUIRED_TOKEN}`) {
      sendJSON(res, 401, { error: "Unauthorized: invalid Bearer token" });
      return;
    }
  }

  if (req.method === "DELETE") {
    const sid = req.headers["mcp-session-id"];
    if (typeof sid === "string") sessions.delete(sid);
    res.writeHead(204);
    res.end();
    return;
  }

  if (req.method !== "POST") {
    sendJSON(res, 405, { error: "Method Not Allowed" });
    return;
  }

  let raw = "";
  req.on("data", (chunk) => (raw += chunk));
  req.on("end", () => {
    let msg;
    try {
      msg = JSON.parse(raw);
    } catch {
      sendJSON(res, 400, { jsonrpc: "2.0", id: null, error: { code: -32700, message: "Parse error" } });
      return;
    }

    if (msg.method === "initialize") {
      const sid = crypto.randomUUID();
      sessions.set(sid, { createdAt: Date.now() });
      sendJSON(
        res,
        200,
        {
          jsonrpc: "2.0",
          id: msg.id ?? null,
          result: {
            protocolVersion: "2025-03-26",
            serverInfo: {
              name: "notifierai-http-test-mcp",
              title: "NotifierAI Local HTTP MCP Server",
              version: "1.0.0"
            },
            capabilities: { tools: { listChanged: false } },
            instructions: "Local Streamable HTTP MCP test server running on Node.js."
          }
        },
        { "Mcp-Session-Id": sid }
      );
      return;
    }

    if (msg.method === "notifications/initialized") {
      res.writeHead(202);
      res.end();
      return;
    }

    const sid = req.headers["mcp-session-id"];
    if (typeof sid === "string" && !sessions.has(sid)) {
      sendJSON(res, 404, { error: "Session not found" });
      return;
    }

    if (msg.method === "tools/list") {
      sendJSON(res, 200, {
        jsonrpc: "2.0",
        id: msg.id ?? null,
        result: { tools: TOOLS }
      });
      return;
    }

    if (msg.method === "tools/call") {
      const name = msg.params?.name;
      const args = msg.params?.arguments || {};
      if (name === "echo_notification_context") {
        sendJSON(res, 200, {
          jsonrpc: "2.0",
          id: msg.id ?? null,
          result: {
            content: [{ type: "text", text: `Remote HTTP MCP received: ${args.message || "(empty)"}` }],
            isError: false
          }
        });
        return;
      }
      if (name === "lookup_order_status") {
        sendJSON(res, 200, {
          jsonrpc: "2.0",
          id: msg.id ?? null,
          result: {
            content: [
              {
                type: "text",
                text: `Order ${args.order_id || "UNKNOWN"}: In transit via regional courier (live HTTP MCP response).`
              }
            ],
            isError: false
          }
        });
        return;
      }
      sendJSON(res, 200, {
        jsonrpc: "2.0",
        id: msg.id ?? null,
        result: {
          content: [{ type: "text", text: `Unknown tool: ${name}` }],
          isError: true
        }
      });
      return;
    }

    sendJSON(res, 200, {
      jsonrpc: "2.0",
      id: msg.id ?? null,
      error: { code: -32601, message: `Method not found: ${msg.method}` }
    });
  });
});

server.listen(PORT, "0.0.0.0", () => {
  console.log(`NotifierAI test MCP server listening on http://localhost:${PORT}/mcp`);
});
