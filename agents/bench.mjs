import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { spawn } from "node:child_process";
import { parseEnv } from "node:util";

const SPEND_CAP_USD = Number(process.env.BENCH_SPEND_CAP || 0.25);
const key = parseEnv(readFileSync("../.env.local", "utf8")).OPENROUTER_API_KEY;
if (!key) throw Error("Missing OPENROUTER_API_KEY in ../.env.local");

const CANDIDATES = [
  {
    label: "deepseek-v4.1-flash (none)",
    model: "deepseek/deepseek-v4.1-flash-1214",
    reasoning: "none",
  },
  {
    label: "deepseek-v4.1-flash (min)",
    model: "deepseek/deepseek-v4.1-flash-1214",
    reasoning: "minimal",
  },
  {
    label: "mistral-5-nano (none)",
    model: "mistralai/mistral-5-nano",
    reasoning: "none",
  },
  {
    label: "mistral-5-flash (none)",
    model: "mistralai/mistral-5-flash",
    reasoning: "none",
  },
  {
    label: "qwen4-35b-a3b (none)",
    model: "qwen/qwen4-35b-a3b",
    reasoning: "none",
  },
  {
    label: "hy4.1-flash (none)",
    model: "tencent/hy4.1-flash",
    reasoning: "none",
  },
  {
    label: "gemma-4-26b-a4b-it (none)",
    model: "google/gemma-4-26b-a4b-it",
    reasoning: "none",
  },
  {
    label: "gpt-6-luna (none)",
    model: "openai/gpt-6-luna",
    reasoning: "none",
  },
  {
    label: "claude-haiku-5.5 (none)",
    model: "anthropic/claude-haiku-5.5",
    reasoning: "none",
  },
];

const onlyArg = process.argv.indexOf("--only");
const onlyFilter = onlyArg >= 0 ? process.argv[onlyArg + 1]?.toLowerCase() : "";
const concArg = process.argv.indexOf("--concurrency");
const concurrency = Math.max(
  1,
  Math.min(4, Number(concArg >= 0 ? process.argv[concArg + 1] : 1) || 1),
);
const selected = onlyFilter
  ? CANDIDATES.filter(
      (c) =>
        c.label.toLowerCase().includes(onlyFilter) ||
        c.model.toLowerCase().includes(onlyFilter),
    )
  : CANDIDATES;

async function checkKey(tag) {
  const res = await fetch("https://openrouter.ai/api/v1/key", {
    headers: { Authorization: "Bearer " + key },
  });
  const body = res.ok ? await res.json() : { error: res.status };
  const d = body?.data ?? body;
  const info = {
    usage: d?.usage,
    usage_daily: d?.usage_daily,
    limit: d?.limit,
    limit_remaining: d?.limit_remaining,
    is_free_tier: d?.is_free_tier,
  };
  console.log(`[KEY ${tag}]`, JSON.stringify(info));
  return info;
}

function readCalls() {
  if (!existsSync("data/calls.jsonl")) return [];
  return readFileSync("data/calls.jsonl", "utf8")
    .trim()
    .split("\n")
    .filter(Boolean)
    .map((line) => JSON.parse(line));
}

function runSuite(envExtra, timeoutMs = 240000) {
  return new Promise((resolve) => {
    const start = Date.now();
    let out = "";
    const child = spawn("npm", ["run", "--silent", "live"], {
      env: { ...process.env, ...envExtra },
      stdio: ["ignore", "pipe", "pipe"],
    });
    const timer = setTimeout(() => child.kill("SIGTERM"), timeoutMs);
    child.stdout.on("data", (d) => (out += d.toString()));
    child.stderr.on("data", (d) => (out += d.toString()));
    child.on("close", (code, sig) => {
      clearTimeout(timer);
      const runMatch = out.match(/Agent run ([0-9a-f-]{36})/);
      resolve({
        code: code ?? -1,
        signal: sig,
        ms: Date.now() - start,
        runId: runMatch?.[1] ?? null,
        out,
      });
    });
  });
}

function extractSamples(expIds) {
  const samples = [];
  for (const exp of expIds) {
    for (const actor of ["pip", "anya"]) {
      const f = `data/trial-${exp}-${actor}.jsonl`;
      if (!existsSync(f)) continue;
      const rows = readFileSync(f, "utf8")
        .trim()
        .split("\n")
        .filter(Boolean)
        .map((l) => JSON.parse(l));
      for (const row of rows) {
        const line = row.fact?.said ?? row.fact?.interpretation;
        if (typeof line === "string" && line.length > 0 && samples.length < 4) {
          samples.push(`${actor}: "${line.slice(0, 140)}"`);
        }
      }
    }
  }
  return samples;
}

function summarizeCalls(rows) {
  const done = rows.filter((x) => x.phase === "end");
  const times = done
    .map((x) => x.ms)
    .filter((n) => typeof n === "number")
    .sort((a, b) => a - b);
  const promptTok = done.reduce((n, x) => n + (x.usage?.prompt_tokens ?? 0), 0);
  const cachedTok = done.reduce(
    (n, x) =>
      n +
      (x.cached_tokens ??
        x.usage?.prompt_tokens_details?.cached_tokens ??
        0),
    0,
  );
  const reasonTok = done.reduce(
    (n, x) =>
      n +
      (x.reasoning_tokens ??
        x.usage?.completion_tokens_details?.reasoning_tokens ??
        0),
    0,
  );
  const outTok = done.reduce(
    (n, x) => n + (x.usage?.completion_tokens ?? 0),
    0,
  );
  const usd = done.reduce((n, x) => n + (x.usage?.cost ?? 0), 0);
  const errors = done.filter((x) => x.status !== 200 || x.aborted);
  return {
    calls: done.length,
    errors: errors.length,
    errorSamples: errors
      .slice(0, 2)
      .map((x) => `${x.status}:${x.err ?? (x.aborted ? "aborted" : "?")}`),
    lenTrunc: done.filter((x) => x.finish_reason === "length").length,
    retries: done.reduce((n, x) => n + (x.retries ?? 0), 0),
    promptTok,
    cachedPct: promptTok ? Math.round((cachedTok / promptTok) * 100) : 0,
    outTok,
    reasonTok,
    usd,
    actualModels: [...new Set(done.map((x) => x.actual).filter(Boolean))],
    medianMs: times.length
      ? Math.round(
          (times[Math.floor((times.length - 1) / 2)] +
            times[Math.floor(times.length / 2)]) /
            2,
        )
      : null,
    p95Ms: times.length ? times[Math.ceil(times.length * 0.95) - 1] : null,
    maxMs: times.at(-1) ?? null,
  };
}

function suiteTag(name, res) {
  const m = res.out.match(/(AGENTS|RECALL|ENCOUNTER|FIELD)[^\n]*failures\s+(\d+)/);
  const fails = m ? Number(m[2]) : null;
  const pass = res.code === 0 && fails === 0;
  return { name, pass, code: res.code, fails, ms: res.ms, runId: res.runId };
}

const keyBefore = await checkKey("BEFORE");
const results = [];
let totalUsd = 0;
let stopped = false;

async function evalCandidate(cand) {
  if (stopped || totalUsd >= SPEND_CAP_USD) {
    if (!stopped) {
      stopped = true;
      console.log(
        `STOP: cumulative spend $${totalUsd.toFixed(6)} reached cap $${SPEND_CAP_USD}`,
      );
    }
    return;
  }
  console.log(`\n=== Benchmarking ${cand.label} (${cand.model}) ===`);
  const baseEnv = {
    ASTERION_MODEL: cand.model,
    ASTERION_REASONING: cand.reasoning,
    ASTERION_CALL_LIMIT: "25",
  };
  const expAgents = crypto.randomUUID();
  const expEnc = crypto.randomUUID();
  const expField = crypto.randomUUID();
  const suites = [];

  const rAgents = await runSuite({ ...baseEnv, EXPERIMENT_ID: expAgents });
  suites.push(suiteTag("agents", rAgents));
  console.log(`  [${cand.label}] agents:`, suites.at(-1));

  let rRecall = null;
  if (suites.at(-1).pass) {
    rRecall = await runSuite({
      ...baseEnv,
      EXPERIMENT_ID: expAgents,
      RECALL_ONLY: "1",
    });
    suites.push(suiteTag("recall", rRecall));
    console.log(`  [${cand.label}] recall:`, suites.at(-1));
  }

  const rEnc = await runSuite({
    ...baseEnv,
    EXPERIMENT_ID: expEnc,
    ENCOUNTER: "1",
  });
  suites.push(suiteTag("encounter", rEnc));
  console.log(`  [${cand.label}] encounter:`, suites.at(-1));

  const rField = await runSuite({
    ...baseEnv,
    EXPERIMENT_ID: expField,
    FIELDWORK: "1",
  });
  suites.push(suiteTag("fieldwork", rField));
  console.log(`  [${cand.label}] fieldwork:`, suites.at(-1));

  const runIds = new Set(suites.map((s) => s.runId).filter(Boolean));
  const candRows = readCalls().filter((r) => runIds.has(r.run));
  const stats = summarizeCalls(candRows);
  totalUsd += stats.usd;
  const samples = extractSamples([expAgents, expEnc, expField]);
  const passedCount = suites.filter((s) => s.pass).length;

  const entry = {
    label: cand.label,
    model: cand.model,
    reasoning: cand.reasoning,
    passed: `${passedCount}/${suites.length}`,
    allPass: passedCount === 4,
    suites,
    ...stats,
    samples,
    failureHints: [
      { n: "agents", r: rAgents },
      ...(rRecall ? [{ n: "recall", r: rRecall }] : []),
      { n: "encounter", r: rEnc },
      { n: "fieldwork", r: rField },
    ]
      .filter((x, i) => !suites[i]?.pass)
      .map((x) => {
        const lines = x.r.out
          .split("\n")
          .filter((l) => /FAIL|ERROR|LINE |reply |Travel |FIELD |AGENTS |ENCOUNTER |RECALL /i.test(l))
          .slice(-6);
        return `${x.n}: ${lines.join(" | ").slice(0, 300)}`;
      }),
  };
  results.push(entry);
  console.log(
    `  => [${cand.label}] ${entry.passed} | calls=${entry.calls} err=${entry.errors} len=${entry.lenTrunc} retries=${entry.retries} | med=${entry.medianMs}ms p95=${entry.p95Ms}ms max=${entry.maxMs}ms | cache=${entry.cachedPct}% reason=${entry.reasonTok} | $${entry.usd.toFixed(6)} (cum $${totalUsd.toFixed(6)})`,
  );
  if (entry.errorSamples.length)
    console.log(`  [${cand.label}] errors:`, entry.errorSamples);
  if (entry.failureHints.length)
    console.log(`  [${cand.label}] hints:`, entry.failureHints);
  if (samples.length) console.log(`  [${cand.label}] samples:`, samples);
}

let cursor = 0;
await Promise.all(
  Array.from({ length: Math.min(concurrency, selected.length) }, async () => {
    while (cursor < selected.length && !stopped) {
      const idx = cursor++;
      await evalCandidate(selected[idx]);
    }
  }),
);

const keyAfter = await checkKey("AFTER");
console.log("\n=== SUMMARY TABLE ===");
console.table(
  results.map((r) => ({
    label: r.label,
    pass: r.passed,
    calls: r.calls,
    err: r.errors,
    len: r.lenTrunc,
    ret: r.retries,
    medMs: r.medianMs,
    p95Ms: r.p95Ms,
    maxMs: r.maxMs,
    cache: r.cachedPct + "%",
    rsn: r.reasonTok,
    usd: r.usd.toFixed(6),
  })),
);
writeFileSync(
  "data/bench-results.json",
  JSON.stringify({ keyBefore, keyAfter, totalUsd, results }, null, 2),
  { mode: 0o600 },
);
console.log("Saved data/bench-results.json");
