/** Check the API helper without browser or UI mocking. */
import assert from "node:assert/strict";
import { api, ApiError, setSession } from "../client/src/lib.js";

const originalFetch = globalThis.fetch;
const originalWindow = globalThis.window;
const events = [];
globalThis.window = { dispatchEvent: (event) => events.push(event) };
const errorBody = {
  error: {
    code: "ASSET_ID_EXISTS",
    message: "An asset with this ID already exists.",
    fields: { assetId: "Choose a unique Asset ID." },
    requestId: "request-123",
  },
};
try {
  setSession({ csrfToken: "csrf-test" });
  globalThis.fetch = async (_url, options) => {
    assert.equal(options.credentials, "same-origin");
    assert.equal(options.headers.get("X-CSRF-Token"), "csrf-test");
    return Response.json(errorBody, { status: 409 });
  };
  await assert.rejects(api("/api/assets", { method: "POST" }), (error) => {
    assert(error instanceof ApiError);
    assert.equal(error.status, 409);
    assert.equal(error.code, "ASSET_ID_EXISTS");
    assert.equal(error.requestId, "request-123");
    assert.equal(error.fields.assetId, "Choose a unique Asset ID.");
    return true;
  });
  globalThis.fetch = async () => {
    throw new TypeError("Failed to fetch");
  };
  await assert.rejects(api("/api/assets"), {
    name: "ApiError",
    code: "NETWORK_ERROR",
    status: 0,
  });
  globalThis.fetch = async () => {
    throw new DOMException("Aborted", "AbortError");
  };
  await assert.rejects(api("/api/assets"), { name: "AbortError" });
  globalThis.fetch = async () =>
    new Response("proxy error", {
      status: 502,
      headers: { "X-Request-ID": "proxy-123" },
    });
  await assert.rejects(api("/api/assets"), {
    code: "INVALID_RESPONSE",
    requestId: "proxy-123",
    status: 502,
  });
  globalThis.fetch = async () =>
    Response.json(
      { error: { ...errorBody.error, code: "LOGIN_RATE_LIMITED" } },
      { status: 429, headers: { "Retry-After": "900" } },
    );
  await assert.rejects(api("/api/auth/login", { method: "POST" }), {
    code: "LOGIN_RATE_LIMITED",
    retryAfter: 900,
  });
  globalThis.fetch = async () =>
    Response.json(
      { error: { ...errorBody.error, code: "SESSION_EXPIRED" } },
      { status: 401 },
    );
  await assert.rejects(api("/api/assets"), { code: "SESSION_EXPIRED" });
  assert.equal(events.length, 1);
  assert.equal(events[0].detail.code, "SESSION_EXPIRED");
  await assert.rejects(api("/api/auth/login", { method: "POST" }));
  assert.equal(events.length, 1);
  globalThis.fetch = async () => new Response(null, { status: 204 });
  assert.equal(await api("/api/auth/logout", { method: "POST" }), null);
  setSession(null);
  globalThis.fetch = async (_url, options) => {
    assert.equal(options.headers.has("X-CSRF-Token"), false);
    return Response.json({ ok: true });
  };
  assert.deepEqual(await api("/api/assets"), { ok: true });
  console.log("Client API error checks passed.");
} finally {
  globalThis.fetch = originalFetch;
  globalThis.window = originalWindow;
  setSession(null);
}
