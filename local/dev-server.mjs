// Local test server. Not used in production.
// Serves index.html pointed at the local database, forwards /rest/v1 to PostgREST,
// and offers /local-login.html to sign in as a fake test user (Google sign-in
// cannot run locally). Run: node local/dev-server.mjs, then open http://localhost:8080
import http from "node:http";
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const PORT = 8080;
const REST = "http://127.0.0.1:54330";
const SECRET = "local-only-jwt-secret-at-least-32-characters";
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");

const b64 = (o) => Buffer.from(JSON.stringify(o)).toString("base64url");
function jwt(claims) {
  const head = b64({ alg: "HS256", typ: "JWT" }), body = b64(claims);
  const sig = crypto.createHmac("sha256", SECRET).update(head + "." + body).digest("base64url");
  return head + "." + body + "." + sig;
}
const exp = Math.floor(Date.now() / 1000) + 7 * 24 * 3600;
const ANON = jwt({ role: "anon", iss: "local", exp });

// Must match the users that local/rls-test.sql puts in auth.users.
const USERS = {
  clerk: { id: "11111111-1111-1111-1111-111111111111", email: "clerk@example.test" },
  member: { id: "22222222-2222-2222-2222-222222222222", email: "member@example.test" },
  outsider: { id: "33333333-3333-3333-3333-333333333333", email: "outsider@example.test" },
};
function session(u) {
  const access_token = jwt({ sub: u.id, email: u.email, role: "authenticated", aud: "authenticated", exp });
  return {
    access_token, token_type: "bearer", expires_in: exp - Math.floor(Date.now() / 1000), expires_at: exp,
    refresh_token: "local", user: { id: u.id, email: u.email, aud: "authenticated", role: "authenticated",
      app_metadata: { provider: "google" }, user_metadata: {}, created_at: new Date().toISOString() },
  };
}

function loginPage() {
  const rows = Object.entries(USERS).map(([k, u]) =>
    `<p><button onclick='go(${JSON.stringify(JSON.stringify(session(u)))})'>Sign in as ${k} (${u.email})</button></p>`).join("");
  return `<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Local test sign in</title>
<body style="font:16px system-ui;padding:20px"><h1>Local test sign in</h1><p>Stands in for Google on this computer only.</p>${rows}
<script>function go(s){localStorage.setItem("sb-localhost-auth-token",s);location.href="/"}</script>`;
}

http.createServer((req, res) => {
  const url = new URL(req.url, "http://localhost");
  if (url.pathname.startsWith("/rest/v1/")) {
    const target = REST + url.pathname.slice("/rest/v1".length) + url.search;
    const headers = { ...req.headers }; delete headers.host;
    const up = http.request(target, { method: req.method, headers }, (r) => { res.writeHead(r.statusCode, r.headers); r.pipe(res); });
    up.on("error", (e) => { res.writeHead(502); res.end(String(e)); });
    return req.pipe(up);
  }
  if (url.pathname.startsWith("/auth/v1/")) { res.writeHead(204); return res.end(); } // sign out
  if (url.pathname === "/local-login.html") { res.writeHead(200, { "content-type": "text/html" }); return res.end(loginPage()); }
  if (url.pathname === "/" || url.pathname === "/index.html") {
    const html = fs.readFileSync(path.join(ROOT, "index.html"), "utf8")
      .replace(/var SUPABASE_URL = "[^"]*";/, "var SUPABASE_URL = " + JSON.stringify("http://localhost:" + PORT) + ";")
      .replace(/var SUPABASE_KEY = "[^"]*";/, "var SUPABASE_KEY = " + JSON.stringify(ANON) + ";");
    res.writeHead(200, { "content-type": "text/html; charset=utf-8" }); return res.end(html);
  }
  res.writeHead(404); res.end("Not found");
}).listen(PORT, () => console.log("Open http://localhost:" + PORT + "  (test sign in: /local-login.html)"));
