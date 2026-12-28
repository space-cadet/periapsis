import { readFileSync } from "node:fs";
const entries = readFileSync("data/calls.jsonl", "utf8")
  .trim()
  .split("\n")
  .map((line) => JSON.parse(line));
const groups = Map.groupBy(entries, (row) => row.run);
function summarize(rows) {
  const done = rows.filter((x) => x.phase === "end");
  const times = done.map((x) => x.ms).sort((a, b) => a - b);
  const sum = (field) => done.reduce((n, x) => n + (x.usage?.[field] ?? 0), 0);
  return {
    started: rows.filter((x) => x.phase === "start").length,
    ended: done.length,
    missingCost: done.filter((x) => x.usage?.cost == null).length,
    errors: done.filter((x) => x.status !== 200 || x.aborted).length,
    input: sum("prompt_tokens"),
    output: sum("completion_tokens"),
    usd: sum("cost").toFixed(8),
    medianMs: times.length
      ? (times[Math.floor((times.length - 1) / 2)] +
          times[Math.floor(times.length / 2)]) /
        2
      : null,
    p95Ms: times[Math.ceil(times.length * 0.95) - 1],
    maxMs: times.at(-1),
  };
}
console.table({
  ...Object.fromEntries(
    Array.from(groups, ([run, rows]) => [run.slice(0, 8), summarize(rows)]),
  ),
  all: summarize(entries),
});
