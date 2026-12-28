import { readFileSync } from "node:fs";
const entries = readFileSync("data/calls.jsonl", "utf8")
  .trim()
  .split("\n")
  .filter(Boolean)
  .map((line) => JSON.parse(line));
const groups = Map.groupBy(entries, (row) => row.run);
function summarize(rows) {
  const done = rows.filter((x) => x.phase === "end");
  const times = done.map((x) => x.ms).sort((a, b) => a - b);
  const sum = (field) => done.reduce((n, x) => n + (x.usage?.[field] ?? 0), 0);
  const promptTok = sum("prompt_tokens");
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
  return {
    started: rows.filter((x) => x.phase === "start").length,
    ended: done.length,
    decisions: done.filter((x) => x.kind === "decision").length,
    errors: done.filter((x) => x.status !== 200 || x.aborted).length,
    lenTrunc: done.filter((x) => x.finish_reason === "length").length,
    retries: done.reduce((n, x) => n + (x.retries ?? 0), 0),
    input: promptTok,
    cachedPct: promptTok ? `${Math.round((cachedTok / promptTok) * 100)}%` : "0%",
    output: sum("completion_tokens"),
    reasonTok,
    usd: sum("cost").toFixed(6),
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
console.table({
  ...Object.fromEntries(
    Array.from(groups, ([run, rows]) => [run.slice(0, 8), summarize(rows)]),
  ),
  all: summarize(entries),
});
