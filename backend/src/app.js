import express from "express";
import multer from "multer";
import {
  randomBytes,
  randomUUID,
  createHash,
  scrypt as scryptCallback,
  timingSafeEqual,
} from "node:crypto";
import { promisify } from "node:util";
import { mkdirSync, writeFileSync, unlinkSync } from "node:fs";
import { resolve } from "node:path";
import { openDatabase } from "./db.js";

const scrypt = promisify(scryptCallback);
const statuses = ["pending", "inProgress", "completed", "rejected"];
const now = () => new Date().toISOString();
const digest = (x) => createHash("sha256").update(x).digest("hex");
function fail(status, code, message, fields = {}) {
  throw Object.assign(new Error(message), { status, code, fields });
}
function object(body, allowed) {
  if (!body || typeof body !== "object" || Array.isArray(body))
    fail(422, "VALIDATION_ERROR", "Objek diperlukan");
  for (const key of Object.keys(body))
    if (!allowed.includes(key))
      fail(422, "VALIDATION_ERROR", "Kolom tidak diizinkan", {
        [key]: "Tidak diizinkan",
      });
}
function text(value, key, min = 1, max = 200) {
  if (
    typeof value !== "string" ||
    value.trim().length < min ||
    value.trim().length > max ||
    /[\u0000-\u0008\u000b\u000c\u000e-\u001f]/.test(value)
  )
    fail(422, "VALIDATION_ERROR", "Data tidak valid", {
      [key]: `${min}–${max} karakter diperlukan`,
    });
  return value.trim();
}
function email(value) {
  const v = text(value, "email", 3, 254).toLowerCase();
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(v))
    fail(422, "VALIDATION_ERROR", "Email tidak valid");
  return v;
}
function password(value) {
  if (typeof value !== "string" || value.length < 10 || value.length > 128)
    fail(422, "VALIDATION_ERROR", "Password harus 10–128 karakter");
  return value;
}
async function hashPassword(value) {
  const salt = randomBytes(16).toString("hex");
  return salt + ":" + (await scrypt(value, salt, 64)).toString("hex");
}
async function verifyPassword(value, hash) {
  const [salt, key] = hash.split(":");
  return timingSafeEqual(
    Buffer.from(key, "hex"),
    await scrypt(value, salt, 64),
  );
}
const userView = (u) => ({
  id: u.id,
  name: u.name,
  email: u.email,
  nim: u.nim,
  studyProgram: u.study_program,
  role: u.role,
  createdAt: u.created_at,
});

export function createApp({
  dbPath = process.env.DB_PATH || "./data/campus.sqlite",
  uploadDir = process.env.UPLOAD_DIR || "./data/photos",
  corsAllowLocalhost = process.env.CORS_ALLOW_LOCALHOST === "true",
  corsOrigins = (process.env.CORS_ORIGINS || "")
    .split(",")
    .map((s) => s.trim())
    .filter(Boolean),
} = {}) {
  const db = openDatabase(dbPath);
  const photoDir = resolve(uploadDir);
  mkdirSync(photoDir, { recursive: true, mode: 0o700 });
  const app = express();
  app.disable("x-powered-by");
  app.use((req, res, next) => {
    res.set({
      "X-Content-Type-Options": "nosniff",
      "Cache-Control": "no-store",
      "X-Frame-Options": "DENY",
    });
    next();
  });
  // CORS bersifat opt-in (default mati). Dipakai hanya agar Flutter web
  // (flutter run -d chrome, port acak) bisa memanggil API saat development.
  const isLocalOrigin = (o) =>
    /^https?:\/\/(localhost|127\.0\.0\.1)(:\d{1,5})?$/.test(o);
  app.use((req, res, next) => {
    const origin = req.get("Origin");
    if (
      origin &&
      (corsOrigins.includes(origin) ||
        (corsAllowLocalhost && isLocalOrigin(origin)))
    ) {
      res.set({
        "Access-Control-Allow-Origin": origin,
        Vary: "Origin",
        "Access-Control-Allow-Headers": "Authorization, Content-Type",
        "Access-Control-Allow-Methods": "GET, POST, PATCH, OPTIONS",
        "Access-Control-Max-Age": "600",
      });
      if (req.method === "OPTIONS") return res.status(204).end();
    }
    next();
  });
  function limiter(max, windowMs) {
    const hits = new Map();
    return (req, res, next) => {
      const t = Date.now();
      const key = req.ip;
      let item = hits.get(key);
      if (!item || item.until <= t) {
        item = { count: 0, until: t + windowMs };
        hits.set(key, item);
      }
      if (hits.size > 10000)
        for (const [k, v] of hits) if (v.until <= t) hits.delete(k);
      if (hits.size > 10000)
        return next(
          Object.assign(new Error("Terlalu banyak permintaan"), {
            status: 429,
            code: "RATE_LIMITED",
          }),
        );
      if (++item.count > max) {
        res.set("Retry-After", String(Math.ceil((item.until - t) / 1000)));
        return next(
          Object.assign(new Error("Terlalu banyak permintaan"), {
            status: 429,
            code: "RATE_LIMITED",
          }),
        );
      }
      next();
    };
  }
  app.use(limiter(300, 60000));
  app.use(express.json({ limit: "32kb", strict: true }));
  const api = express.Router();
  app.use("/api/v1", api);
  api.get("/health", (req, res) => res.json({ data: { status: "ok" } }));
  api.use("/auth", limiter(20, 15 * 60000));
  function transaction(fn) {
    db.exec("BEGIN IMMEDIATE");
    try {
      const result = fn();
      db.exec("COMMIT");
      return result;
    } catch (e) {
      db.exec("ROLLBACK");
      throw e;
    }
  }
  function session(user) {
    const token = randomBytes(32).toString("hex");
    const expiresAt = new Date(Date.now() + 7 * 86400000).toISOString();
    db.prepare("INSERT INTO sessions VALUES(?,?,?)").run(
      digest(token),
      user.id,
      expiresAt,
    );
    return { user: userView(user), token, expiresAt };
  }
  async function createUser(body, role) {
    const name = text(body.name, "name", 2, 100),
      mail = email(body.email),
      pass = password(body.password);
    const nim = role === "student" ? text(body.nim, "nim", 1, 40) : null;
    const study =
      role === "student"
        ? text(body.studyProgram, "studyProgram", 2, 100)
        : null;
    const hash = await hashPassword(pass);
    const id = randomUUID();
    db.prepare("INSERT INTO users VALUES(?,?,?,?,?,?,?,?)").run(
      id,
      name,
      mail,
      nim,
      study,
      hash,
      role,
      now(),
    );
    return db.prepare("SELECT * FROM users WHERE id=?").get(id);
  }
  const createAdmin = (body) => createUser(body, "admin");
  api.post("/auth/register", async (req, res) => {
    object(req.body, ["name", "nim", "studyProgram", "email", "password"]);
    const u = await createUser(req.body, "student");
    res.status(201).json({ data: session(u) });
  });
  api.post("/auth/login", async (req, res) => {
    object(req.body, ["email", "password", "selectedRole"]);
    const mail = email(req.body.email);
    const pass = text(req.body.password, "password", 1, 128);
    const u = db.prepare("SELECT * FROM users WHERE email=?").get(mail);
    const valid = await verifyPassword(
      pass,
      u?.password_hash || "00000000000000000000000000000000:" + "00".repeat(64),
    );
    if (!u || !valid)
      fail(401, "INVALID_CREDENTIALS", "Email atau password salah");
    if (req.body.selectedRole !== undefined && req.body.selectedRole !== u.role)
      fail(403, "ROLE_MISMATCH", "Peran tidak sesuai");
    res.json({ data: session(u) });
  });
  api.use((req, res, next) => {
    const token = /^Bearer ([a-f0-9]{64})$/.exec(
      req.get("Authorization") || "",
    )?.[1];
    if (!token) fail(401, "UNAUTHENTICATED", "Silakan masuk");
    const hash = digest(token);
    const u = db
      .prepare(
        "SELECT u.* FROM users u JOIN sessions s ON s.user_id=u.id WHERE s.token_hash=? AND s.expires_at>?",
      )
      .get(hash, now());
    if (!u) fail(401, "UNAUTHENTICATED", "Sesi tidak berlaku");
    req.user = u;
    req.tokenHash = hash;
    next();
  });
  const role = (expected) => (req, res, next) => {
    if (req.user.role !== expected) fail(403, "FORBIDDEN", "Akses ditolak");
    next();
  };
  api.post("/auth/logout", (req, res) => {
    db.prepare("DELETE FROM sessions WHERE token_hash=?").run(req.tokenHash);
    res.json({ data: { loggedOut: true } });
  });
  api.get("/me", (req, res) => res.json({ data: userView(req.user) }));
  api.patch("/me", (req, res) => {
    object(req.body, ["name", "email", "nim", "studyProgram"]);
    if (!Object.keys(req.body).length)
      fail(422, "VALIDATION_ERROR", "Perubahan diperlukan");
    const u = req.user;
    const b = req.body;
    if (
      u.role === "admin" &&
      (b.nim !== undefined || b.studyProgram !== undefined)
    )
      fail(422, "VALIDATION_ERROR", "Kolom khusus mahasiswa");
    db.prepare(
      "UPDATE users SET name=?,email=?,nim=?,study_program=? WHERE id=?",
    ).run(
      b.name === undefined ? u.name : text(b.name, "name", 2, 100),
      b.email === undefined ? u.email : email(b.email),
      b.nim === undefined ? u.nim : text(b.nim, "nim", 1, 40),
      b.studyProgram === undefined
        ? u.study_program
        : text(b.studyProgram, "studyProgram", 2, 100),
      u.id,
    );
    res.json({
      data: userView(db.prepare("SELECT * FROM users WHERE id=?").get(u.id)),
    });
  });
  function accessible(id, user) {
    const r = db
      .prepare(
        "SELECT r.*,u.name reporter_name FROM reports r JOIN users u ON u.id=r.owner_id WHERE r.id=?",
      )
      .get(id);
    if (!r || (user.role !== "admin" && r.owner_id !== user.id))
      fail(404, "NOT_FOUND", "Laporan tidak ditemukan");
    return r;
  }
  function reportView(r) {
    const photos = db
      .prepare(
        "SELECT * FROM report_photos WHERE report_id=? ORDER BY position",
      )
      .all(r.id)
      .map((p) => ({
        id: p.id,
        url: `/api/v1/reports/${r.id}/photos/${p.id}`,
        mime: p.mime,
        size: p.size,
      }));
    const updates = db
      .prepare(
        "SELECT x.*,u.name officer_name FROM report_updates x JOIN users u ON u.id=x.admin_id WHERE report_id=? ORDER BY x.rowid",
      )
      .all(r.id)
      .map((x) => ({
        id: x.id,
        oldStatus: x.old_status,
        status: x.status,
        response: x.response,
        officerName: x.officer_name,
        createdAt: x.created_at,
      }));
    return {
      id: r.id,
      code: r.code,
      facilityName: r.facility_name,
      title: r.facility_name,
      location: r.location,
      category: r.category,
      status: r.status,
      description: r.description,
      reporterId: r.owner_id,
      reporterName: r.reporter_name,
      createdAt: r.created_at,
      updatedAt: r.updated_at,
      photos,
      imageUrl: photos[0]?.url || "",
      officerResponse:
        updates.filter((x) => x.response !== null).at(-1)?.response || null,
      updates,
    };
  }
  function filters(req) {
    const q = req.query;
    object(q, ["status", "q", "page", "pageSize", "from", "to"]);
    const clauses = [],
      params = [];
    if (req.user.role !== "admin") {
      clauses.push("r.owner_id=?");
      params.push(req.user.id);
    }
    if (q.status !== undefined) {
      if (!statuses.includes(q.status))
        fail(422, "VALIDATION_ERROR", "Status tidak valid");
      clauses.push("r.status=?");
      params.push(q.status);
    }
    if (q.q !== undefined) {
      const search = text(q.q, "q", 1, 100);
      clauses.push(
        "(r.code LIKE ? ESCAPE '!' OR r.facility_name LIKE ? ESCAPE '!' OR r.location LIKE ? ESCAPE '!' OR r.description LIKE ? ESCAPE '!')",
      );
      const like = "%" + search.replace(/[!%_]/g, "!$&") + "%";
      params.push(like, like, like, like);
    }
    const dates = {};
    for (const key of ["from", "to"])
      if (q[key] !== undefined) {
        if (
          typeof q[key] !== "string" ||
          !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,3})?Z$/.test(q[key]) ||
          !Number.isFinite(Date.parse(q[key]))
        )
          fail(422, "VALIDATION_ERROR", "Periode harus ISO UTC");
        dates[key] = new Date(q[key]).toISOString();
        if (dates[key].slice(0, 19) !== q[key].slice(0, 19))
          fail(422, "VALIDATION_ERROR", "Tanggal tidak valid");
        clauses.push(`r.created_at ${key === "from" ? ">=" : "<"} ?`);
        params.push(dates[key]);
      }
    if (dates.from && dates.to && dates.from >= dates.to)
      fail(422, "VALIDATION_ERROR", "from harus sebelum to");
    return {
      where: clauses.length ? " WHERE " + clauses.join(" AND ") : "",
      params,
      dates,
    };
  }
  function stats(f) {
    const result = {
      total: 0,
      pending: 0,
      inProgress: 0,
      completed: 0,
      rejected: 0,
      resolutionRate: 0,
    };
    for (const row of db
      .prepare(
        "SELECT r.status,count(*) n FROM reports r" +
          f.where +
          " GROUP BY r.status",
      )
      .all(...f.params)) {
      result[row.status] = row.n;
      result.total += row.n;
    }
    result.resolutionRate = result.total
      ? (result.completed / result.total) * 100
      : 0;
    return result;
  }
  api.get("/reports", (req, res) => {
    const f = filters(req);
    const integer = (v, fallback, max) => {
      if (v === undefined) return fallback;
      if (
        typeof v !== "string" ||
        !/^\d+$/.test(v) ||
        !Number.isSafeInteger(+v) ||
        +v < 1 ||
        +v > max
      )
        fail(422, "VALIDATION_ERROR", "Paginasi tidak valid");
      return +v;
    };
    const page = integer(req.query.page, 1, 1000000),
      pageSize = integer(req.query.pageSize, 20, 100);
    const total = db
      .prepare("SELECT count(*) n FROM reports r" + f.where)
      .get(...f.params).n;
    const rows = db
      .prepare(
        "SELECT r.*,u.name reporter_name FROM reports r JOIN users u ON u.id=r.owner_id" +
          f.where +
          " ORDER BY r.created_at DESC,r.id DESC LIMIT ? OFFSET ?",
      )
      .all(...f.params, pageSize, (page - 1) * pageSize);
    res.json({
      data: rows.map(reportView),
      meta: { page, pageSize, total, totalPages: Math.ceil(total / pageSize) },
    });
  });
  const upload = multer({
    storage: multer.memoryStorage(),
    limits: {
      fileSize: 5 * 1024 * 1024,
      files: 3,
      fields: 4,
      fieldSize: 10000,
      parts: 7,
    },
  }).array("photos", 3);
  function imageMime(b) {
    if (
      b.length >= 45 &&
      b.subarray(0, 8).equals(Buffer.from("89504e470d0a1a0a", "hex")) &&
      b.toString("ascii", 12, 16) === "IHDR" &&
      b.includes(Buffer.from("IEND")) &&
      b.readUInt32BE(16) > 0 &&
      b.readUInt32BE(20) > 0
    )
      return "image/png";
    if (
      b.length >= 12 &&
      b[0] === 255 &&
      b[1] === 216 &&
      b[2] === 255 &&
      b[b.length - 2] === 255 &&
      b[b.length - 1] === 217
    )
      return "image/jpeg";
    if (
      b.length >= 20 &&
      b.toString("ascii", 0, 4) === "RIFF" &&
      b.toString("ascii", 8, 12) === "WEBP" &&
      ["VP8 ", "VP8L", "VP8X"].includes(b.toString("ascii", 12, 16)) &&
      b.readUInt32LE(4) + 8 === b.length
    )
      return "image/webp";
    fail(
      415,
      "UNSUPPORTED_MEDIA",
      "Foto harus PNG, JPEG, atau WebP dengan isi sesuai tipe",
    );
  }
  api.post("/reports", role("student"), upload, (req, res) => {
    object(req.body, ["category", "facilityName", "location", "description"]);
    const b = req.body;
    const values = [
      text(b.category, "category", 2, 100),
      text(b.facilityName, "facilityName", 2, 200),
      text(b.location, "location", 2, 200),
      text(b.description, "description", 5, 5000),
    ];
    const files = (req.files || []).map((f) => {
      const mime = imageMime(f.buffer);
      if (mime !== f.mimetype)
        fail(415, "UNSUPPORTED_MEDIA", "MIME foto tidak sesuai isi");
      return { ...f, mime, id: randomUUID(), key: randomUUID() };
    });
    const id = randomUUID(),
      stamp = now(),
      written = [];
    try {
      transaction(() => {
        db.prepare("INSERT INTO reports VALUES(?,?,?,?,?,?,?,?,?,?)").run(
          id,
          "CF-" + randomBytes(8).toString("hex").toUpperCase(),
          req.user.id,
          ...values,
          "pending",
          stamp,
          stamp,
        );
        for (const [i, f] of files.entries()) {
          const path = resolve(photoDir, f.key);
          writeFileSync(path, f.buffer, { flag: "wx", mode: 0o600 });
          written.push(path);
          db.prepare("INSERT INTO report_photos VALUES(?,?,?,?,?,?)").run(
            f.id,
            id,
            f.key,
            f.mime,
            f.size,
            i,
          );
        }
      });
    } catch (e) {
      for (const path of written) unlinkSync(path);
      throw e;
    }
    res.status(201).json({ data: reportView(accessible(id, req.user)) });
  });
  api.get("/reports/:id", (req, res) =>
    res.json({ data: reportView(accessible(req.params.id, req.user)) }),
  );
  api.get("/reports/:id/photos/:photoId", (req, res) => {
    accessible(req.params.id, req.user);
    const p = db
      .prepare("SELECT * FROM report_photos WHERE id=? AND report_id=?")
      .get(req.params.photoId, req.params.id);
    if (!p || !/^[a-f0-9-]{36}$/.test(p.storage_key))
      fail(404, "NOT_FOUND", "Foto tidak ditemukan");
    res.type(p.mime);
    res.set("Content-Disposition", "inline");
    res.sendFile(resolve(photoDir, p.storage_key), (err) => {
      if (err && !res.headersSent)
        res
          .status(404)
          .json({
            error: {
              code: "NOT_FOUND",
              message: "Foto tidak ditemukan",
              fields: {},
            },
          });
    });
  });
  api.patch("/reports/:id/status", role("admin"), (req, res) => {
    const r = accessible(req.params.id, req.user);
    object(req.body, ["status", "response"]);
    const status = req.body.status === undefined ? r.status : req.body.status;
    if (!statuses.includes(status))
      fail(422, "VALIDATION_ERROR", "Status tidak valid");
    const response =
      req.body.response === undefined
        ? null
        : text(req.body.response, "response", 1, 5000);
    if (status === r.status && response === null)
      fail(422, "VALIDATION_ERROR", "Perubahan diperlukan");
    transaction(() => {
      const stamp = now();
      db.prepare("UPDATE reports SET status=?,updated_at=? WHERE id=?").run(
        status,
        stamp,
        r.id,
      );
      db.prepare("INSERT INTO report_updates VALUES(?,?,?,?,?,?,?)").run(
        randomUUID(),
        r.id,
        req.user.id,
        r.status,
        status,
        response,
        stamp,
      );
    });
    res.json({ data: reportView(accessible(r.id, req.user)) });
  });
  api.get("/dashboard", (req, res) => {
    const f = filters(req);
    const rows = db
      .prepare(
        "SELECT r.*,u.name reporter_name FROM reports r JOIN users u ON u.id=r.owner_id" +
          f.where +
          " ORDER BY r.created_at DESC,r.id DESC LIMIT 5",
      )
      .all(...f.params);
    res.json({
      data: { stats: stats(f), recentReports: rows.map(reportView) },
    });
  });
  api.get("/statistics", role("admin"), (req, res) => {
    const f = filters(req),
      counts = stats(f);
    res.json({
      data: {
        stats: counts,
        percentages: Object.fromEntries(
          statuses.map((s) => [
            s,
            counts.total ? (counts[s] / counts.total) * 100 : 0,
          ]),
        ),
        period: { from: f.dates.from || null, to: f.dates.to || null },
      },
    });
  });
  app.use((req, res) =>
    res
      .status(404)
      .json({
        error: {
          code: "NOT_FOUND",
          message: "Rute tidak ditemukan",
          fields: {},
        },
      }),
  );
  app.use((err, req, res, next) => {
    if (res.headersSent) return next(err);
    let status = err.status || 500,
      code = err.code || "INTERNAL_ERROR",
      message = err.message;
    if (err instanceof multer.MulterError) {
      status = [
        "LIMIT_FILE_SIZE",
        "LIMIT_FILE_COUNT",
        "LIMIT_UNEXPECTED_FILE",
        "LIMIT_PART_COUNT",
      ].includes(err.code)
        ? 413
        : 422;
      code = "UPLOAD_REJECTED";
      message = "Maksimal 3 foto, masing-masing 5 MiB; periksa kolom formulir";
    }
    if (err.code?.startsWith("ERR_SQLITE")) {
      if (/UNIQUE constraint/.test(err.message)) {
        status = 409;
        code = "CONFLICT";
        message = "Email atau NIM sudah digunakan";
      } else status = 500;
    }
    if (status === 400) {
      code = "INVALID_JSON";
      message = "JSON tidak valid";
    }
    if (status === 413) {
      code = "PAYLOAD_TOO_LARGE";
      message = "Permintaan melebihi batas";
    }
    if (status >= 500) {
      code = "INTERNAL_ERROR";
      message = "Kesalahan internal server";
    }
    res
      .status(status)
      .json({ error: { code, message, fields: err.fields || {} } });
  });
  return { app, db, createAdmin };
}
