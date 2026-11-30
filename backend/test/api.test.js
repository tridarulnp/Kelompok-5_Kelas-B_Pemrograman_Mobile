import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, readdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

// Removing any access check, validation, transaction or persisted session breaks this real HTTP lifecycle.
test("real multi-role lifecycle, isolation, uploads, transactions and restart", async () => {
  const { createApp } = await import("../src/app.js");
  const dir = mkdtempSync(join(tmpdir(), "campus-test-"));
  const options = {
    dbPath: join(dir, "test.sqlite"),
    uploadDir: join(dir, "photos"),
  };
  let service, server, base;
  async function open() {
    service = createApp(options);
    server = service.app.listen(0, "127.0.0.1");
    await new Promise((r) => server.once("listening", r));
    base = `http://127.0.0.1:${server.address().port}/api/v1`;
  }
  async function close() {
    await new Promise((r) => server.close(r));
    service.db.close();
  }
  async function req(path, method = "GET", body, token, expected = 200) {
    const response = await fetch(base + path, {
      method,
      headers: {
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
        ...(body && !(body instanceof FormData)
          ? { "Content-Type": "application/json" }
          : {}),
      },
      body: body
        ? body instanceof FormData
          ? body
          : JSON.stringify(body)
        : undefined,
    });
    const json = await response.json();
    assert.equal(response.status, expected, JSON.stringify(json));
    return json;
  }
  const registration = (n) => ({
    name: `Student ${n}`,
    nim: `NIM${n}`,
    studyProgram: "Informatika",
    email: `student${n}@example.test`,
    password: "correct-password-123",
  });
  const png = Buffer.from(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aN1sAAAAASUVORK5CYII=",
    "base64",
  );
  function form(count = 1, bytes = png, type = "image/png") {
    const f = new FormData();
    for (const [k, v] of Object.entries({
      category: "Ruang Kelas",
      facilityName: "AC rusak",
      location: "Gedung A",
      description: "Tidak dingin",
    }))
      f.set(k, v);
    for (let i = 0; i < count; i++)
      f.append("photos", new Blob([bytes], { type }), "evidence.png");
    return f;
  }
  try {
    await open();
    await req("/auth/register", "POST", {}, null, 422);
    await req(
      "/auth/register",
      "POST",
      { ...registration(0), role: "admin" },
      null,
      422,
    );
    const a = (await req("/auth/register", "POST", registration(1), null, 201))
      .data;
    const b = (await req("/auth/register", "POST", registration(2), null, 201))
      .data;
    await req("/auth/register", "POST", registration(1), null, 409);
    await req(
      "/auth/login",
      "POST",
      { email: registration(1).email, password: "wrong" },
      null,
      401,
    );
    await req(
      "/auth/login",
      "POST",
      {
        email: registration(1).email,
        password: registration(1).password,
        selectedRole: "admin",
      },
      null,
      403,
    );
    const adminUser = await service.createAdmin({
      name: "Officer",
      email: "admin@example.test",
      password: "operator-password-123",
    });
    const admin = (
      await req("/auth/login", "POST", {
        email: adminUser.email,
        password: "operator-password-123",
        selectedRole: "admin",
      })
    ).data;
    await req("/me", "GET", null, null, 401);
    await req("/me", "PATCH", { role: "admin" }, a.token, 422);
    await req("/me", "PATCH", { name: "Updated Student" }, a.token);
    await req("/me", "PATCH", { email: registration(2).email }, a.token, 409);
    await req("/reports", "POST", form(), admin.token, 403);
    const report = (await req("/reports", "POST", form(3), a.token, 201)).data;
    assert.equal(report.title, "AC rusak");
    assert.equal(report.photos.length, 3);
    assert.equal(report.status, "pending");
    assert.equal(report.reporterName, "Updated Student");
    await req(`/reports/${report.id}`, "GET", null, b.token, 404);
    const photo = report.photos[0].url;
    for (const [token, status] of [
      [null, 401],
      [b.token, 404],
      [a.token, 200],
      [admin.token, 200],
    ]) {
      const r = await fetch(base + photo.replace("/api/v1", ""), {
        headers: token ? { Authorization: `Bearer ${token}` } : {},
      });
      assert.equal(r.status, status);
      if (status === 200)
        assert.deepEqual(Buffer.from(await r.arrayBuffer()), png);
    }
    assert.equal(
      (
        await fetch(
          base.replace("/api/v1", "") + "/uploads/" + report.photos[0].id,
        )
      ).status,
      404,
    );
    const before = service.db.prepare("SELECT count(*) n FROM reports").get().n;
    await req("/reports", "POST", form(4), a.token, 413);
    await req(
      "/reports",
      "POST",
      form(1, Buffer.from("not a PNG")),
      a.token,
      415,
    );
    await req("/reports", "POST", form(1, png, "image/jpeg"), a.token, 415);
    await req(
      "/reports",
      "POST",
      form(1, Buffer.alloc(5 * 1024 * 1024 + 1)),
      a.token,
      413,
    );
    const invalid = form();
    invalid.set("location", "");
    await req("/reports", "POST", invalid, a.token, 422);
    assert.equal(
      service.db.prepare("SELECT count(*) n FROM reports").get().n,
      before,
    );
    assert.equal(readdirSync(options.uploadDir).length, 3);
    service.db.exec(
      "CREATE TRIGGER force_failure BEFORE INSERT ON report_photos BEGIN SELECT RAISE(ABORT,'forced'); END;",
    );
    await req("/reports", "POST", form(), a.token, 500);
    service.db.exec("DROP TRIGGER force_failure");
    assert.equal(
      service.db.prepare("SELECT count(*) n FROM reports").get().n,
      before,
    );
    assert.equal(readdirSync(options.uploadDir).length, 3);
    await req(
      `/reports/${report.id}/status`,
      "PATCH",
      { status: "completed", response: "Selesai" },
      a.token,
      403,
    );
    await req(
      `/reports/${report.id}/status`,
      "PATCH",
      { status: "unknown" },
      admin.token,
      422,
    );
    await req(
      `/reports/${report.id}/status`,
      "PATCH",
      { status: "inProgress", response: "Sedang diperbaiki" },
      admin.token,
    );
    await req(
      `/reports/${report.id}/status`,
      "PATCH",
      { response: "Teknisi tiba" },
      admin.token,
    );
    await req(
      `/reports/${report.id}/status`,
      "PATCH",
      { status: "completed", response: "Sudah dingin" },
      admin.token,
    );
    const detail = (await req(`/reports/${report.id}`, "GET", null, a.token))
      .data;
    assert.equal(detail.updates.length, 3);
    assert.equal(detail.officerResponse, "Sudah dingin");
    const own = await req("/reports?q=AC&pageSize=1", "GET", null, a.token);
    assert.equal(own.meta.total, 1);
    assert.equal((await req("/reports", "GET", null, b.token)).meta.total, 0);
    for (const q of [
      "page=0",
      "pageSize=101",
      "status=bad",
      "from=nonsense",
      "from=2027-01-02T00:00:00Z&to=2027-01-01T00:00:00Z",
    ])
      await req("/reports?" + q, "GET", null, a.token, 422);
    assert.equal(
      (await req("/dashboard", "GET", null, a.token)).data.stats.completed,
      1,
    );
    assert.equal(
      (await req("/dashboard", "GET", null, b.token)).data.stats.total,
      0,
    );
    await req("/statistics", "GET", null, a.token, 403);
    assert.equal(
      (await req("/statistics", "GET", null, admin.token)).data.percentages
        .completed,
      100,
    );
    assert.equal(
      (
        await req(
          "/statistics?to=" + encodeURIComponent(report.createdAt),
          "GET",
          null,
          admin.token,
        )
      ).data.stats.total,
      0,
    );
    assert.equal(
      (
        await req(
          "/statistics?from=" + encodeURIComponent(report.createdAt),
          "GET",
          null,
          admin.token,
        )
      ).data.stats.total,
      1,
    );
    await close();
    await open();
    assert.equal(
      (await req(`/reports/${report.id}`, "GET", null, a.token)).data.status,
      "completed",
    );
    assert.equal(
      (await req("/me", "GET", null, a.token)).data.name,
      "Updated Student",
    );
    const hashes = service.db.prepare("SELECT token_hash FROM sessions").all();
    assert.ok(hashes.every((x) => x.token_hash !== a.token));
    await req("/auth/logout", "POST", {}, a.token);
    await req("/me", "GET", null, a.token, 401);
    const login = (
      await req("/auth/login", "POST", {
        email: registration(1).email,
        password: registration(1).password,
      })
    ).data;
    service.db
      .prepare("UPDATE sessions SET expires_at=? WHERE user_id=?")
      .run("2000-01-01T00:00:00.000Z", login.user.id);
    await req("/me", "GET", null, login.token, 401);
    for (let i = 0; i < 25; i++) {
      const r = await fetch(base + "/auth/login", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ email: "none@example.test", password: "wrong" }),
      });
      if (r.status === 429) break;
      if (i === 24) assert.fail("auth limiter did not activate");
    }
    console.log(
      "HTTP lifecycle: student A/B + admin, 3 real PNGs, rollback, IDOR, MIME/size/count limits, statistics and persisted sessions verified",
    );
  } finally {
    if (server?.listening) await close();
    rmSync(dir, { recursive: true, force: true });
  }
});
