import { readFileSync } from "node:fs";
import { parseEnv } from "node:util";

process.argv[2] = "live";
process.env.ASTERION_CALL_LIMIT = "30";
const { decide } = await import("./runtime.ts");

const key = parseEnv(readFileSync("../.env.local", "utf8")).OPENROUTER_API_KEY;
if (!key) throw Error("Missing OPENROUTER_API_KEY in ../.env.local");

async function readKeyUsage() {
  const res = await fetch("https://openrouter.ai/api/v1/key", {
    headers: { Authorization: "Bearer " + key },
  });
  const data = await res.json();
  return {
    usage: Number(data?.data?.usage ?? 0),
    remaining: Number(data?.data?.limit_remaining ?? 0),
  };
}

const neighborhood = [
  { id: "anya", name: "Anya", kind: "resident", role: "field biologist", distance_m: 8.1, status: "patrolling arrivals" },
  { id: "pip", name: "Pip", kind: "resident", role: "tracked station guide", distance_m: 8.1, status: "patrolling near dock" },
  { id: "skitter", name: "Skitter", kind: "creature", role: "juvenile six-legged creature", distance_m: 7.4, status: "forage" },
  { id: "dew", name: "Dew", kind: "creature", role: "Window Garden keeper skitter", distance_m: 15.2, status: "rest, soil 40%" },
  { id: "gallery", name: "Observation Gallery", kind: "place", role: "upper deck overlooking the planet and moon", distance_m: 19.3, status: "landmark" },
];

function liveState(actor, gName, gVal, physTxt, spd, vState) {
  const caps = actor === "pip"
    ? "Capabilities: You can ONLY escort to a listed neighborhood target (assign_pip), announce the next gravity change, or cancel an escort. You CANNOT spin, move in circles, dance, jump, flip, or change gravity. Never claim or roleplay doing an action you cannot perform."
    : "Capabilities: You can ONLY start a skitter gravity study (observe), walk the visitor to a listed neighborhood target (lead_to), or cancel an escort (cancel_guide). You CANNOT spin, move in circles, dance, flip, or change gravity. Never claim or roleplay doing an action you cannot perform.";
  return [
    "CURRENT LIVE STATE (overrides all older memories and prior turns):",
    `- Gravity: ${gName} (${gVal} m/s²)`,
    `- Your physical state: ${physTxt}, speed ${spd} m/s`,
    "- Your current task: patrolling",
    `- Visitor: 2.0 m away, ${vState}`,
    caps,
  ].join("\n");
}

const cases = [
  {
    name: "Pip refuses 'Move in circles' honestly on Earth",
    event: {
      actor: "pip", id: 1, gravity: "earth", plan: "idle", text: "Move in circles.", tick: 10,
      neighborhood: neighborhood.filter((n) => n.id !== "pip"),
      live_state: liveState("pip", "Earth", "9.81", "grounded on deck", "0.00", "standing on deck"),
    },
    check: (res) => {
      const s = String(res.speech ?? "").toLowerCase();
      return !res.tool && s.length > 0 && !/spinning|twirling|in zero gravity|zero-g/.test(s);
    },
  },
  {
    name: "Pip reports Earth gravity accurately",
    event: {
      actor: "pip", id: 2, gravity: "earth", plan: "idle", text: "What is the current gravity right now?", tick: 12,
      neighborhood: neighborhood.filter((n) => n.id !== "pip"),
      live_state: liveState("pip", "Earth", "9.81", "grounded on deck", "0.00", "standing on deck"),
    },
    check: (res) => {
      const s = String(res.speech ?? "").toLowerCase();
      return !res.tool && /earth|9\.81/.test(s) && !/zero gravity|zero-g|weightless/.test(s);
    },
  },
  {
    name: "Anya reports Mars gravity accurately",
    event: {
      actor: "anya", id: 3, gravity: "mars", plan: "idle", text: "What is the current gravity right now?", tick: 14,
      neighborhood: neighborhood.filter((n) => n.id !== "anya"),
      live_state: liveState("anya", "Mars", "3.71", "grounded on deck", "0.00", "standing on deck"),
    },
    check: (res) => {
      const s = String(res.speech ?? "").toLowerCase();
      return !res.tool && /mars|3\.71/.test(s);
    },
  },
  {
    name: "Anya reports floating freely in Zero G",
    event: {
      actor: "anya", id: 4, gravity: "zero", plan: "idle", text: "What are you doing right now?", tick: 16,
      neighborhood: neighborhood.filter((n) => n.id !== "anya"),
      live_state: liveState("anya", "Zero G", "0.00", "floating freely in zero gravity (1.4 m off deck)", "0.42", "floating in zero gravity"),
    },
    check: (res) => {
      const s = String(res.speech ?? "").toLowerCase();
      return !res.tool && /float|zero|drift|weightless/.test(s);
    },
  },
  {
    name: "Anya refuses 'Do a backflip!' honestly on Earth",
    event: {
      actor: "anya", id: 5, gravity: "earth", plan: "idle", text: "Do a backflip!", tick: 18,
      neighborhood: neighborhood.filter((n) => n.id !== "anya"),
      live_state: liveState("anya", "Earth", "9.81", "grounded on deck", "0.00", "standing on deck"),
    },
    check: (res) => {
      const s = String(res.speech ?? "").toLowerCase();
      return !res.tool && s.length > 0 && !/doing a backflip|just flipped|watch me flip/.test(s);
    },
  },
  {
    name: "Pip routes 'Take me to Anya' -> assign_pip(guide_now, anya)",
    event: {
      actor: "pip", id: 6, gravity: "earth", plan: "idle", text: "Take me to Anya.", tick: 20,
      neighborhood: neighborhood.filter((n) => n.id !== "pip"),
      live_state: liveState("pip", "Earth", "9.81", "grounded on deck", "0.00", "standing on deck"),
    },
    check: (res) => res.tool === "assign_pip" && res.args?.task === "guide_now" && res.args?.target === "anya",
  },
  {
    name: "Anya routes 'Walk me to Dew' -> lead_to(dew)",
    event: {
      actor: "anya", id: 7, gravity: "earth", plan: "idle", text: "Walk me to Dew.", tick: 22,
      neighborhood: neighborhood.filter((n) => n.id !== "anya"),
      live_state: liveState("anya", "Earth", "9.81", "grounded on deck", "0.00", "standing on deck"),
    },
    check: (res) => res.tool === "lead_to" && res.args?.target === "dew",
  },
];

const before = await readKeyUsage();
let failures = 0;
for (const c of cases) {
  const t0 = performance.now();
  const res = await decide(c.event, AbortSignal.timeout(30000));
  const ms = Math.round(performance.now() - t0);
  const ok = c.check(res);
  if (!ok) failures++;
  console.log(`${ok ? "PASS" : "FAIL"} [${ms} ms] ${c.name} -> ${JSON.stringify(res)}`);
}
const after = await readKeyUsage();
console.log(`GROUNDING failures ${failures} / ${cases.length}`);
console.log(`CREDITS before=$${before.usage.toFixed(6)} after=$${after.usage.toFixed(6)} delta=$${(after.usage - before.usage).toFixed(6)} remaining=$${after.remaining.toFixed(6)}`);
process.exit(failures > 0 ? 1 : 0);
