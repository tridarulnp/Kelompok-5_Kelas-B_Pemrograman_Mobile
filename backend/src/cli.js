import { createInterface } from "node:readline/promises";
import { createApp } from "./app.js";

const command = process.argv[2];
if (!["migrate", "admin"].includes(command)) {
  console.error("Gunakan: npm run migrate | npm run admin");
  process.exit(1);
}
const service = createApp();
try {
  if (command === "migrate") console.log("Migrasi 001 siap (idempoten).");
  else {
    let body;
    if (process.stdin.isTTY) {
      const rl = createInterface({
        input: process.stdin,
        output: process.stdout,
      });
      const name = await rl.question("Nama admin: "),
        email = await rl.question("Email admin: ");
      rl.close();
      process.stdout.write("Password (10–128 karakter, disembunyikan): ");
      const password = await new Promise((resolve, reject) => {
        let value = "";
        process.stdin.setRawMode(true);
        process.stdin.resume();
        const onData = (b) => {
          for (const ch of b.toString()) {
            if (ch === "\u0003") {
              finish();
              reject(new Error("Dibatalkan"));
              return;
            }
            if (ch === "\r" || ch === "\n") {
              finish();
              resolve(value);
              return;
            }
            if (ch === "\u007f" || ch === "\b") value = value.slice(0, -1);
            else if (ch >= " ") value += ch;
          }
        };
        const finish = () => {
          process.stdin.off("data", onData);
          process.stdin.setRawMode(false);
          process.stdin.pause();
          process.stdout.write("\n");
        };
        process.stdin.on("data", onData);
      });
      body = { name, email, password };
    } else {
      // JSON stdin supports local automation without credentials in argv or logs.
      let input = "";
      for await (const chunk of process.stdin) {
        input += chunk;
        if (input.length > 4096) throw new Error("Input terlalu besar");
      }
      body = JSON.parse(input);
    }
    await service.createAdmin(body);
    console.log("Admin dibuat; password tidak dicetak.");
  }
} catch (err) {
  console.error(
    err.code?.startsWith("ERR_SQLITE")
      ? "Email sudah digunakan atau data tidak valid."
      : err.message,
  );
  process.exitCode = 1;
} finally {
  service.db.close();
}
