import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, rmSync } from "node:fs";
import { join } from "node:path";
import { tmpdir } from "node:os";
import { createApp } from "../src/app.js";

async function withServer(options, fn) {
  const dir = mkdtempSync(join(tmpdir(), "campus-cors-"));
  const service = createApp({
    dbPath: join(dir, "db.sqlite"),
    uploadDir: join(dir, "photos"),
    ...options,
  });
  const server = service.app.listen(0, "127.0.0.1");
  await new Promise((r) => server.once("listening", r));
  const base = `http://127.0.0.1:${server.address().port}/api/v1`;
  try {
    await fn(base);
  } finally {
    await new Promise((r) => server.close(r));
    service.db.close();
    rmSync(dir, { recursive: true, force: true });
  }
}

test("CORS mati secara default", async () => {
  await withServer({ corsAllowLocalhost: false, corsOrigins: [] }, async (base) => {
    const res = await fetch(`${base}/health`, {
      headers: { Origin: "http://localhost:51215" },
    });
    assert.equal(res.status, 200);
    assert.equal(res.headers.get("access-control-allow-origin"), null);
  });
});

test("CORS localhost opt-in: preflight dan origin asing", async () => {
  await withServer({ corsAllowLocalhost: true, corsOrigins: [] }, async (base) => {
    const pre = await fetch(`${base}/auth/login`, {
      method: "OPTIONS",
      headers: {
        Origin: "http://localhost:51215",
        "Access-Control-Request-Method": "POST",
        "Access-Control-Request-Headers": "authorization,content-type",
      },
    });
    assert.equal(pre.status, 204);
    assert.equal(
      pre.headers.get("access-control-allow-origin"),
      "http://localhost:51215",
    );
    assert.match(pre.headers.get("access-control-allow-headers"), /Authorization/);

    const foreign = await fetch(`${base}/health`, {
      headers: { Origin: "https://evil.example" },
    });
    assert.equal(foreign.status, 200);
    assert.equal(foreign.headers.get("access-control-allow-origin"), null);

    const lookalike = await fetch(`${base}/health`, {
      headers: { Origin: "http://localhost.evil.example" },
    });
    assert.equal(lookalike.headers.get("access-control-allow-origin"), null);
  });
});
