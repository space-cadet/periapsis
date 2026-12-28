# OpenRouter LLM & decision-model benchmarks

Verified 28 December 2026 via `agents/bench.mjs` (4 live suites: `agents`, `recall`, `encounter`, `fieldwork`) and `agents/bench_decisions.mjs` against OpenRouter. Total LLM benchmark sweep spend: \$0.012086 (`keyBefore` \$0.045842 → `keyAfter` \$0.057611).

## 9-model LLM sweep (`agents/bench.mjs`)

| Model / effort | Suites | Calls | Err | Trunc | Retries | Median | Max | Reason tok | Cache | Cost (USD) | Decision |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| `deepseek/deepseek-v4.1-flash-1214` (`none`) | **4/4** | 21 | 0 | 0 | 0 | 1,767 ms | 3,285 ms | 0 | 0% | \$0.001244 | **Selected primary** (`~deepseek/deepseek-flash-latest`) |
| `deepseek/deepseek-v4.1-flash-1214` (`minimal`) | 4/4 | 22 | 0 | 1 | 1 | 2,143 ms | 3,563 ms | 3,789 | 12% | \$0.002248 | Worse latency/truncation; `none` preferred |
| `google/gemma-4-26b-a4b-it` (`none`) | 2/3 | 16 | 0 | 0 | 0 | 923 ms | 2,622 ms | 0 | 23% | \$0.000489 | **Selected fast banter tier** (tools disabled) |
| `mistralai/mistral-5-nano` (`none`) | 4/4 | 21 | 0 | 0 | 4 | 2,874 ms | 5,323 ms | 5,069 | 0% | \$0.001313 | Rejected: ignored `reasoning: none` |
| `tencent/hy4.1-flash` (`none`) | 4/4 | 21 | 0 | 0 | 0 | 3,185 ms | 12,027 ms | 0 | 5% | \$0.000754 | Rejected: 12 s tail spike |
| `anthropic/claude-haiku-5.5` (`none`) | 4/4 | 21 | 0 | 0 | 0 | 2,191 ms | 2,608 ms | 0 | 0% | \$0.002706 | Rejected: leaked raw reasoning into `content` |
| `qwen/qwen4-35b-a3b` (`none`) | 2/3 | 20 | 0 | 0 | 0 | 1,914 ms | 3,055 ms | 0 | 0% | \$0.000618 | Rejected: over-eager tool calling |
| `openai/gpt-6-luna` (`none`) | 2/3 | 20 | 0 | 0 | 0 | 2,072 ms | 2,782 ms | 0 | 0% | \$0.001094 | Rejected: over-eager tool calling |
| `mistralai/mistral-5-flash` (`none`) | 2/3 | 20 | 4 | 0 | 3 | 3,758 ms | 15,588 ms | 2,661 | 0% | \$0.001620 | Rejected: HTTP 429 rate errors |

`google/gemma-4-26b-a4b-it` is used only for simple non-tool replies flagged by Jev. In playtesting (`0.7.10`), Gemma roleplayed unsupported physical requests (e.g. claiming to spin in zero gravity on Earth), so Jev `unsupported_action` now forces `~deepseek/deepseek-flash-latest` with tools disabled and an explicit live-state grounding block.

## Decision-model sweep (`agents/bench_decisions.mjs`)

- **`~typesafe/jev-latest`** (`typesafe/jev-1.16-20261216`) via `POST https://openrouter.ai/api/v1/decisions`: **25/25 (100%)** across Pip routing, fieldwork/confound checks, ambient salience gating, and memory triage at ~345 ms median and ~\$0.000009/call. Response fields are `answers.<key>.noul` (0..1 float) and `answers.<key>.choice` + `confidence`. **Selected System-One router.**
- **ScaleDown CDMs** (`scaledown/toolcall-fast`, `scaledown/toolcall:free`): unhealthy (HTTP 502 in 9–13 s / 15 s timeouts). Rejected.
- **`typesafe/jev-router`**: routed to heavy reasoning `meta/muse-ember-1.1` (700–1,113 reasoning tokens, 2.6–3.7 s, ~10× cost). Rejected.

## Runtime quirks & credit state

- Always pass `reasoning: { effort: "none" }` with an HTTP 400 compatibility fallback (`none` → `minimal` → omitted) and `temperature` omission fallback for models that reject it.
- Set `max_tokens: 1024` on tool-capable calls (earlier 512-token reasoning budgets caused `finish_reason: "length"` aborts like run `7caf78ad`) plus a single bounded retry on recoverable errors (`length`, empty, bad tool/JSON, markup).
- As of Asterion `0.7.11` verification: OpenRouter key usage **\$0.065643**, remaining **\$1.934357** of \$2.00 limit.
