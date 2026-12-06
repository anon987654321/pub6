#!/usr/bin/env node
// OpenAI-compatible loopback gateway over the z-ai SDK: what GLM.md calls the
// GLM lane. MASTER's Provider speaks to it through the "gateway" preset:
//
//   node MASTER/tools/glm_gateway.js &
//   MASTER_MODEL=gateway:glm-5.3-flash MASTER_GATEWAY_URL=http://127.0.0.1:8080/v1 \
//     MASTER/bin/master fix MASTER
//
// The SDK reads its credentials at request time (.z-ai-config) and this file
// never logs them. Only /v1/chat/completions and /v1/models are served, and
// only on loopback. GATEWAY_SDK_MODULE overrides where the SDK is imported
// from (default: resolved "z-ai-web-dev-sdk").
"use strict";

const http = require("node:http");

const PORT = Number(process.env.GATEWAY_PORT || 8080);

function readBody(req) {
  return new Promise((resolve, reject) => {
    let raw = "";
    req.on("data", (chunk) => { raw += chunk; });
    req.on("end", () => resolve(raw));
    req.on("error", reject);
  });
}

async function main() {
  const modulePath = process.env.GATEWAY_SDK_MODULE || "z-ai-web-dev-sdk";
  const { default: ZAI } = await import(modulePath);
  const zai = await ZAI.create();

  const server = http.createServer(async (req, res) => {
    if (req.method === "POST" && req.url.startsWith("/v1/chat/completions")) {
      let body;
      try {
        body = JSON.parse(await readBody(req));
      } catch {
        res.writeHead(400, { "Content-Type": "application/json" });
        res.end(JSON.stringify({ error: { message: "bad json" } }));
        return;
      }
      try {
        const resp = await zai.chat.completions.create(body);
        const message = (resp && resp.choices && resp.choices[0] && resp.choices[0].message) || {};
        console.log(JSON.stringify({
          at: new Date().toISOString(),
          model: body.model || null,
          tool_calls: Array.isArray(message.tool_calls) ? message.tool_calls.length : 0,
          content_bytes: (message.content || "").length,
        }));
        res.writeHead(200, { "Content-Type": "application/json" });
        res.end(JSON.stringify(resp));
      } catch (e) {
        console.log(JSON.stringify({ at: new Date().toISOString(), error: String((e && e.message) || e).slice(0, 300) }));
        res.writeHead(502, { "Content-Type": "application/json" });
        res.end(JSON.stringify({ error: { message: String((e && e.message) || e) } }));
      }
      return;
    }
    if (req.method === "GET" && req.url.startsWith("/v1/models")) {
      res.writeHead(200, { "Content-Type": "application/json" });
      res.end(JSON.stringify({ object: "list", data: [{ object: "model", id: "glm-5.3-flash" }] }));
      return;
    }
    res.writeHead(404, { "Content-Type": "application/json" });
    res.end(JSON.stringify({ error: { message: "not found" } }));
  });

  server.requestTimeout = 0;
  server.headersTimeout = 600000;
  server.listen(PORT, "127.0.0.1", () => console.log(`gateway listening on http://127.0.0.1:${PORT}/v1`));
}

main().catch((e) => {
  console.error(String((e && e.message) || e));
  process.exit(1);
});
