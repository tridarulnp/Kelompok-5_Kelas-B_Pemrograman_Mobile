import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, rmSync } from "node:fs";
import { join } from "node:path";
import { tmpdir } from "node:os";
import { createApp } from "../src/app.js";

test("negative types, exact pagination/status counts, update rollback and safe errors", async () => {
  const dir = mkdtempSync(join(tmpdir(), "campus-edge-"));
  const service = createApp({
    dbPath: join(dir, "db.sqlite"),
    uploadDir: join(dir, "photos"),
  });
  const server = service.app.listen(0, "127.0.0.1");
  await new Promise((r) => server.once("listening", r));
  const base = `http://127.0.0.1:${server.address().port}/api/v1`;
  async function req(path, method = "GET", body, token, expected = 200) {
    const response = await fetch(base + path, {
      method,
      headers: {
        "Content-Type": "application/json",
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
      },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    const result = await response.json();
    assert.equal(response.status, expected, JSON.stringify(result));
    if (expected >= 400) {
      assert.equal(typeof result.error.code, "string");
      assert.ok(!JSON.stringify(result).includes("constraint failed"));
    }
    return result;
  }
  try {
    const student = (
      await req(
        "/auth/register",
        "POST",
        {
          name: "Name Student",
          email: "MixedCase@EXAMPLE.test",
          nim: "123",
          studyProgram: "TI",
          password: "student-password",
        },
        null,
        201,
      )
    ).data;
    await req(
      "/auth/register",
      "POST",
      {
        name: "Duplicate NIM",
        email: "other@example.test",
        nim: "123",
        studyProgram: "TI",
        password: "student-password",
      },
      null,
      409,
    );
    await req(
      "/auth/login",
      "POST",
      { email: [], password: "something" },
      null,
      422,
    );
    await req(
      "/auth/login",
      "POST",
      { email: "'OR'1'='1@example.test", password: "something" },
      null,
      401,
    );
    await req("/me", "PATCH", { name: [] }, student.token, 422);
    await req("/me", "PATCH", {}, student.token, 422);
    const officer = await service.createAdmin({
      name: "Admin",
      email: "officer@example.test",
      password: "officer-password",
    });
    const admin = (
      await req("/auth/login", "POST", {
        email: officer.email,
        password: "officer-password",
      })
    ).data;
    await req("/me", "PATCH", { studyProgram: "TI" }, admin.token, 422);
    await req("/me", "PATCH", { name: "Updated Officer" }, admin.token);
    const empty = (await req("/statistics", "GET", undefined, admin.token))
      .data;
    assert.equal(empty.stats.total, 0);
    assert.ok(Object.values(empty.percentages).every((x) => x === 0));
    const reports = [];
    for (let i = 0; i < 4; i++)
      reports.push(
        (
          await req(
            "/reports",
            "POST",
            {
              category: "Meja",
              facilityName: `Meja ${i}`,
              location: "Kelas B",
              description: "Kaki meja patah",
            },
            student.token,
            201,
          )
        ).data,
      );
    assert.equal(reports[0].photos.length, 0);
    assert.equal(reports[0].imageUrl, "");
    await req(
      `/reports/${reports[0].id}/status`,
      "PATCH",
      { status: "rejected", response: "Duplikat" },
      admin.token,
    );
    await req(
      `/reports/${reports[1].id}/status`,
      "PATCH",
      { status: "inProgress" },
      admin.token,
    );
    await req(
      `/reports/${reports[2].id}/status`,
      "PATCH",
      { status: "completed" },
      admin.token,
    );
    for (const status of ["pending", "inProgress", "completed", "rejected"])
      assert.equal(
        (await req("/reports?status=" + status, "GET", undefined, admin.token))
          .meta.total,
        1,
      );
    const pages = [];
    for (let page = 1; page <= 2; page++) {
      const result = await req(
        "/reports?pageSize=2&page=" + page,
        "GET",
        undefined,
        student.token,
      );
      assert.equal(result.meta.total, 4);
      assert.equal(result.meta.totalPages, 2);
      pages.push(...result.data.map((r) => r.id));
    }
    assert.equal(new Set(pages).size, 4);
    assert.equal(
      (await req("/reports?q=%25", "GET", undefined, admin.token)).meta.total,
      0,
    );
    assert.equal(
      (await req("/reports?q=CF-", "GET", undefined, admin.token)).meta.total,
      4,
    );
    await req(
      `/reports/${reports[3].id}/status`,
      "PATCH",
      {},
      admin.token,
      422,
    );
    await req(
      `/reports/${reports[3].id}/status`,
      "PATCH",
      { status: null, response: "Invalid explicit null" },
      admin.token,
      422,
    );
    await req(
      "/reports?from=2026-02-30T00:00:00Z",
      "GET",
      undefined,
      admin.token,
      422,
    );
    await req("/reports?page=1&page=2", "GET", undefined, admin.token, 422);
    await req("/reports?unknown=true", "GET", undefined, admin.token, 422);
    service.db.exec(
      "CREATE TRIGGER fail_update BEFORE INSERT ON report_updates BEGIN SELECT RAISE(ABORT,'forced'); END;",
    );
    await req(
      `/reports/${reports[3].id}/status`,
      "PATCH",
      { status: "completed" },
      admin.token,
      500,
    );
    service.db.exec("DROP TRIGGER fail_update");
    const untouched = (
      await req(`/reports/${reports[3].id}`, "GET", undefined, student.token)
    ).data;
    assert.equal(untouched.status, "pending");
    assert.equal(untouched.updates.length, 0);
    await req(
      `/reports/${reports[0].id}/photos/nonexistent`,
      "GET",
      undefined,
      student.token,
      404,
    );
    const stats = (await req("/statistics", "GET", undefined, admin.token))
      .data;
    assert.equal(stats.stats.total, 4);
    assert.equal(stats.stats.resolutionRate, 25);
    assert.ok(Object.values(stats.percentages).every((x) => x === 25));
    const bad = await fetch(base + "/auth/login", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: "{broken",
    });
    assert.equal(bad.status, 400);
    const huge = await fetch(base + "/auth/login", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ x: "x".repeat(33000) }),
    });
    assert.equal(huge.status, 413);
    const expired = await req('/auth/login', 'POST', {email:'mixedcase@example.test',password:'student-password'});
    service.db.prepare('UPDATE sessions SET expires_at=? WHERE user_id=?').run('2000-01-01T00:00:00.000Z',student.user.id);
    await req('/me','GET',undefined,expired.data.token,401);
    await req('/statistics?from=2026-02-30T00:00:00Z','GET',undefined,admin.token,422);
  } finally {
    await new Promise((r) => server.close(r));
    service.db.close();
    rmSync(dir, { recursive: true, force: true });
  }
});
