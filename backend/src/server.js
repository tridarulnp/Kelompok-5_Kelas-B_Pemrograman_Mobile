import { createApp } from "./app.js";

const port = Number(process.env.PORT || 3000);
const host = process.env.HOST || "127.0.0.1";
if (!Number.isInteger(port) || port < 1 || port > 65535)
  throw new Error("PORT harus 1–65535");
const { app, db } = createApp();
const server = app.listen(port, host, () =>
  console.log(`Campus Facility API: http://${host}:${port}/api/v1`),
);
server.requestTimeout = 30000;
server.headersTimeout = 15000;
server.on("error", (err) => {
  console.error("Server gagal:", err.code);
  db.close();
  process.exitCode = 1;
});
for (const signal of ["SIGINT", "SIGTERM"])
  process.once(signal, () => {
    server.close(() => {
      db.close();
      process.exit(0);
    });
    setTimeout(() => process.exit(1), 5000).unref();
  });
