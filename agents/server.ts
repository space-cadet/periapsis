import { WebSocketServer } from "ws";
import { spawn } from "node:child_process";
import { homedir } from "node:os";
import {
  mode,
  run,
  save,
  model,
  identity,
  journal,
  decide,
  type Actor,
} from "./runtime";
const token = crypto.randomUUID();
const server = new WebSocketServer({
  host: "127.0.0.1",
  port: 0,
  path: "/" + token,
  maxPayload: 8192,
  verifyClient: ({ origin }: { origin?: string }) => !origin,
});
server.on("connection", (socket) => {
  const active = new Map<Actor, AbortController>();
  const latest = new Map<Actor, number>();
  socket.on("close", () => active.forEach((controller) => controller.abort()));
  socket.on("message", async (raw) => {
    try {
      const msg = JSON.parse(raw.toString());
      if (msg.kind === "hello") {
        latest.clear();
        return;
      }
      if (msg.kind === "interrupt") {
        active.get(msg.actor)?.abort();
        return;
      }
      if (!Object.hasOwn(identity, msg.actor)) return;
      if (msg.kind === "memory") {
        journal(save + "-" + msg.actor, msg);
        return;
      }
      if (
        msg.kind !== "turn" ||
        !Number.isSafeInteger(msg.id) ||
        msg.id <= (latest.get(msg.actor) ?? 0)
      )
        return;
      latest.set(msg.actor, msg.id);
      active.get(msg.actor)?.abort();
      const controller = new AbortController();
      active.set(msg.actor, controller);
      try {
        const reply = await decide(msg, controller.signal);
        if (!controller.signal.aborted)
          socket.send(JSON.stringify({ id: msg.id, ...reply }));
      } catch {
        if (!controller.signal.aborted)
          socket.send(JSON.stringify({ id: msg.id, error: true }));
      }
    } catch {
      socket.close(1008);
    }
  });
});
server.on("listening", () => {
  const addr = server.address();
  if (!addr || typeof addr === "string") throw Error("Missing port");
  const env: NodeJS.ProcessEnv = {
    ...process.env,
    ASTERION_LIFE: mode === "play" || process.env.FIELDWORK ? "1" : "0",
    ASTERION_BRIDGE: "ws://127.0.0.1:" + addr.port + "/" + token,
  };
  delete env.OPENROUTER_API_KEY;
  const args =
    mode === "play"
      ? ["res://atrium.tscn"]
      : [
          "--headless",
          ...(mode === "test" && process.env.FIELDWORK
            ? ["--fixed-fps", "90"]
            : []),
          "--script",
          process.env.FIELDWORK
            ? "res://tests/fieldwork_test.gd"
            : process.env.ENCOUNTER
              ? "res://tests/encounter_test.gd"
              : "res://tests/agents_test.gd",
        ];
  console.log("Agent run", run, mode, model);
  if (mode === "play")
    console.log(
      "Fieldwork enabled. F7 toggles autonomous studies. OpenRouter receives personal observations and dialogue. Paid calls capped at 40 per launch.",
    );
  const child = spawn(
    process.env.GODOT ||
      homedir() + "/Applications/Godot.app/Contents/MacOS/Godot",
    ["--path", "../game", ...args],
    { env, stdio: "inherit" },
  );
  const watchdog =
    mode === "play" ? undefined : setTimeout(() => child.kill(), 360000);
  child.on("exit", (code) => {
    clearTimeout(watchdog);
    for (const client of server.clients) client.terminate();
    server.close();
    process.exitCode = code ?? 1;
  });
});
