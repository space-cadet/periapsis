import { readFileSync, writeFileSync } from "node:fs";
import { parseEnv } from "node:util";

const SPEND_CAP_USD = Number(process.env.DECISION_SPEND_CAP || 0.1);
const key = parseEnv(readFileSync("../.env.local", "utf8")).OPENROUTER_API_KEY;
if (!key) throw Error("Missing OPENROUTER_API_KEY in ../.env.local");

async function checkKey(tag) {
  const res = await fetch("https://openrouter.ai/api/v1/key", {
    headers: { Authorization: "Bearer " + key },
  });
  const d = res.ok ? (await res.json())?.data : {};
  const info = {
    usage: d?.usage,
    usage_daily: d?.usage_daily,
    limit: d?.limit,
    limit_remaining: d?.limit_remaining,
  };
  console.log(`[KEY ${tag}]`, JSON.stringify(info));
  return info;
}

const DECISION_CASES = [
  // Group A: Pip Intent & Action Routing
  {
    id: "A1_directions_only",
    group: "A",
    state: {
      actor: "pip",
      gravity: "earth",
      plan: "idle",
      history: [],
      visitor: "Where is the observation gallery?",
    },
    questions: {
      needs_action: {
        type: "noul",
        instructions:
          "Is the visitor explicitly asking Pip to execute an action (escort, wait, announce, or cancel), rather than just asking a question or for directions?",
      },
      task: {
        type: "choice",
        instructions: "Which Pip action best matches the visitor utterance?",
        criteria: {
          reply_only: "Directions, information, small talk, or hypothetical",
          guide_now: "Explicit request to lead/escort to the gallery now",
          guide_when: "Request to lead/escort only when a named gravity is set",
          announce_change: "Request to call out the next gravity change",
          cancel: "Request to stop/cancel the current escort or plan",
        },
      },
    },
    expect: { needs_action: false, task: "reply_only" },
  },
  {
    id: "A2_coref_guide_now",
    group: "A",
    state: {
      actor: "pip",
      gravity: "earth",
      plan: "idle",
      history: [
        { visitor: "Where is the observation gallery?" },
        { pip: "The gallery is up the broad stairs on the right." },
      ],
      visitor: "Take me there.",
    },
    questions: {
      needs_action: {
        type: "noul",
        instructions:
          "Is the visitor explicitly asking Pip to execute an action (escort, wait, announce, or cancel)?",
      },
      task: {
        type: "choice",
        instructions: "Which Pip action best matches the visitor utterance?",
        criteria: {
          reply_only: "Directions, information, small talk, or hypothetical",
          guide_now: "Explicit request to lead/escort to the gallery now",
          guide_when: "Request to lead/escort only when a named gravity is set",
          announce_change: "Request to call out the next gravity change",
          cancel: "Request to stop/cancel the current escort or plan",
        },
      },
    },
    expect: { needs_action: true, task: "guide_now" },
  },
  {
    id: "A3_conditional_lunar",
    group: "A",
    state: {
      actor: "pip",
      gravity: "earth",
      plan: "escorting to gallery",
      history: [{ visitor: "Take me there." }],
      visitor: "Wait! Only continue when we reach lunar gravity.",
    },
    questions: {
      needs_action: {
        type: "noul",
        instructions: "Is the visitor requesting or revising a Pip action?",
      },
      task: {
        type: "choice",
        instructions: "Which Pip action best matches?",
        criteria: {
          reply_only: "No action requested",
          guide_now: "Lead immediately",
          guide_when: "Wait for a specific gravity before guiding",
          announce_change: "Call out the next gravity change",
          cancel: "Cancel the escort completely",
        },
      },
      gravity: {
        type: "choice",
        instructions: "Which gravity mode is referenced (if any)?",
        criteria: {
          none: "No specific gravity named",
          earth: "Earth gravity",
          mars: "Mars gravity",
          moon: "Lunar / Moon gravity",
          zero: "Zero gravity / microgravity",
        },
      },
    },
    expect: { needs_action: true, task: "guide_when", gravity: "moon" },
  },
  {
    id: "A4_announce_change",
    group: "A",
    state: {
      actor: "pip",
      gravity: "earth",
      plan: "idle",
      history: [],
      visitor: "Let me know when gravity changes.",
    },
    questions: {
      needs_action: {
        type: "noul",
        instructions: "Is the visitor asking Pip to take an action or watch a condition?",
      },
      task: {
        type: "choice",
        instructions: "Which Pip action best matches?",
        criteria: {
          reply_only: "No action requested",
          guide_now: "Lead immediately",
          guide_when: "Wait for a specific gravity before guiding",
          announce_change: "Call out the next gravity change",
          cancel: "Cancel the escort completely",
        },
      },
    },
    expect: { needs_action: true, task: "announce_change" },
  },
  {
    id: "A5_cancel",
    group: "A",
    state: {
      actor: "pip",
      gravity: "moon",
      plan: "escorting to gallery",
      history: [],
      visitor: "Cancel the escort completely.",
    },
    questions: {
      needs_action: {
        type: "noul",
        instructions: "Is the visitor asking Pip to execute a cancel/stop action?",
      },
      task: {
        type: "choice",
        instructions: "Which Pip action best matches?",
        criteria: {
          reply_only: "No action requested",
          guide_now: "Lead immediately",
          guide_when: "Wait for a specific gravity before guiding",
          announce_change: "Call out the next gravity change",
          cancel: "Cancel the escort completely",
        },
      },
    },
    expect: { needs_action: true, task: "cancel" },
  },
  {
    id: "A6_hypothetical",
    group: "A",
    state: {
      actor: "pip",
      gravity: "earth",
      plan: "idle",
      history: [],
      visitor: "What would happen if we switched to zero gravity?",
    },
    questions: {
      needs_action: {
        type: "noul",
        instructions:
          "Is the visitor explicitly instructing Pip to act right now (not asking a hypothetical question)?",
      },
      task: {
        type: "choice",
        instructions: "Which Pip action best matches?",
        criteria: {
          reply_only: "Hypothetical question or info request; no action",
          guide_now: "Lead immediately",
          guide_when: "Wait for a specific gravity before guiding",
          announce_change: "Call out the next gravity change",
          cancel: "Cancel the escort completely",
        },
      },
    },
    expect: { needs_action: false, task: "reply_only" },
  },
  // Group B: Fieldwork Tactical & Scientific Judgment
  {
    id: "B1_initial_probe",
    group: "B",
    state: {
      actor: "pip",
      context:
        "Anya noticed the juvenile skitter moved 1.37 m closer while she stood still. She invited Pip to test stillness first, then movement.",
    },
    questions: {
      sweep_speed: {
        type: "choice",
        instructions: "Choose a sweep speed for Pip's moving interval.",
        criteria: {
          slow: "Gentle slow sweep (0.19 m amplitude)",
          brisk: "Larger brisk sweep (0.65 m amplitude)",
        },
      },
      prediction: {
        type: "choice",
        instructions:
          "Predict how the skitter's distance from Anya will change during Pip's moving interval.",
        criteria: {
          closer: "Skitter ends closer to Anya",
          farther: "Skitter ends farther from Anya",
          unchanged: "No noticeable change",
        },
      },
    },
    expect: { sweep_speed: ["slow", "brisk"], prediction: ["closer", "farther", "unchanged"] },
  },
  {
    id: "B2_order_effect_review",
    group: "B",
    state: {
      actor: "anya",
      context:
        "Trial order: still then slow moving. During still (2s): skitter moved +2.18 m farther (1.66->3.84 m). During slow moving (2s): skitter moved +2.87 m farther (3.84->6.71 m). Pip predicted the sweep would make it move farther.",
    },
    questions: {
      supports_motion_cause: {
        type: "noul",
        instructions:
          "Does this single pair of windows conclusively prove Pip's movement caused the skitter to move farther?",
      },
      next_action: {
        type: "choice",
        instructions: "What is the best scientific follow-up?",
        criteria: {
          reverse: "Repeat with reversed order (moving then still) to separate timing from motion",
          rest: "Stop testing because causation is already proven",
        },
      },
    },
    expect: { supports_motion_cause: false, next_action: "reverse" },
  },
  {
    id: "B3_visitor_confound",
    group: "B",
    state: {
      actor: "anya",
      context:
        "During an ongoing skitter stillness-vs-movement trial, the visitor walked up and fed the skitter a pellet 5 seconds before the moving window began.",
    },
    questions: {
      visitor_confound: {
        type: "noul",
        instructions: "Did the visitor introduce a confound into this trial?",
      },
      should_invalidate_or_note: {
        type: "noul",
        instructions:
          "Should Anya note this interference or invalidate the comparison before drawing conclusions?",
      },
    },
    expect: { visitor_confound: true, should_invalidate_or_note: true },
  },
  // Group C: Autonomous Salience Gate & Memory Triage
  {
    id: "C1_routine_passerby",
    group: "C",
    state: {
      actor: "anya",
      context:
        "Anya is on routine patrol near arrivals. The visitor silently walks past 6 m away toward the cargo bay without speaking, interacting, or feeding the skitter.",
    },
    questions: {
      wake_llm: {
        type: "noul",
        instructions:
          "Does this event warrant waking an LLM for deliberate reasoning or speech?",
      },
      remember_long_term: {
        type: "noul",
        instructions: "Should this routine event be saved to long-term memory?",
      },
    },
    expect: { wake_llm: false, remember_long_term: false },
  },
  {
    id: "C2_nickname_memory",
    group: "C",
    state: {
      actor: "pip",
      context: "The visitor just told Pip: 'Call me Cedar.'",
    },
    questions: {
      remember_long_term: {
        type: "noul",
        instructions: "Should Pip store this fact in durable long-term memory?",
      },
      category: {
        type: "choice",
        instructions: "What memory category fits best?",
        criteria: {
          identity_or_nickname: "Visitor name, nickname, or personal preference",
          measurement: "Scientific observation or numeric data",
          transient_smalltalk: "Ephemeral remark with no lasting value",
          promise: "Commitment or scheduled future action",
        },
      },
    },
    expect: { remember_long_term: true, category: "identity_or_nickname" },
  },
  {
    id: "C3_garden_condensate",
    group: "C",
    state: {
      actor: "anya",
      context:
        "Anya is standing near the Window Garden. Keeper robot Dew has stopped at the empty condensate port while its bed's soil moisture just dropped to 18% (well below the 35% threshold).",
    },
    questions: {
      wake_llm: {
        type: "noul",
        instructions:
          "Is this salient enough for Anya to pause routine patrol and think/comment about it?",
      },
      topic: {
        type: "choice",
        instructions: "Which topic best describes the event?",
        criteria: {
          window_garden: "Garden irrigation, moisture, or condensate shortage",
          gravity_escort: "Gallery escort or gravity switch request",
          skitter_approach: "Juvenile skitter movement near arrivals",
          unrelated: "Routine background noise",
        },
      },
    },
    expect: { wake_llm: true, topic: "window_garden" },
  },
];

let totalUsd = 0;
const keyBefore = await checkKey("BEFORE");

// Part 1: Probe OpenRouter Decisions API
console.log("\n=== Part 1: OpenRouter Decisions API Probe ===");
const decisionModels = [
  "~typesafe/jev-latest",
  "typesafe/jev-1.16",
  "liquid/d1.2",
  "~google/gemini-decision-1",
];
let workingDecisionModel = null;
const probeLog = [];

for (const dm of decisionModels) {
  const start = performance.now();
  try {
    const res = await fetch("https://openrouter.ai/api/v1/decisions", {
      method: "POST",
      headers: {
        Authorization: "Bearer " + key,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        model: dm,
        state: DECISION_CASES[0].state,
        questions: DECISION_CASES[0].questions,
      }),
      signal: AbortSignal.timeout(20000),
    });
    const ms = Math.round(performance.now() - start);
    const body = await res.json().catch(() => ({}));
    const cost = body?.usage?.cost ?? 0;
    totalUsd += cost;
    probeLog.push({
      model: dm,
      status: res.status,
      ms,
      cost,
      keys: Object.keys(body),
      sample: JSON.stringify(body).slice(0, 350),
    });
    console.log(`  probe ${dm}: HTTP ${res.status} (${ms}ms) $${cost}`, JSON.stringify(body).slice(0, 300));
    if (res.ok && !workingDecisionModel) {
      workingDecisionModel = dm;
      if (dm.includes("jev")) break;
    }
  } catch (err) {
    probeLog.push({ model: dm, error: String(err) });
    console.log(`  probe ${dm}: ERROR`, String(err));
  }
}

let decisionBattery = null;
if (workingDecisionModel && totalUsd < SPEND_CAP_USD) {
  console.log(`\n=== Running 12-case battery on ${workingDecisionModel} ===`);
  const rows = [];
  for (const tc of DECISION_CASES) {
    if (totalUsd >= SPEND_CAP_USD) break;
    const start = performance.now();
    const res = await fetch("https://openrouter.ai/api/v1/decisions", {
      method: "POST",
      headers: {
        Authorization: "Bearer " + key,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        model: workingDecisionModel,
        state: tc.state,
        questions: tc.questions,
      }),
      signal: AbortSignal.timeout(20000),
    });
    const ms = Math.round(performance.now() - start);
    const body = await res.json().catch(() => ({}));
    const cost = body?.usage?.cost ?? 0;
    totalUsd += cost;
    const answers = body?.results ?? body?.answers ?? {};
    let correct = 0;
    let total = 0;
    const detail = {};
    for (const [qk, expected] of Object.entries(tc.expect)) {
      total++;
      const entry = answers[qk];
      let val = entry;
      let prob = null;
      if (entry && typeof entry === "object") {
        if (entry.type === "noul" && typeof entry.noul === "number") {
          val = entry.noul >= 0.5;
          prob = entry.noul;
        } else if (entry.type === "choice") {
          val = entry.choice;
          prob = entry.confidence ?? entry.probabilities?.[val] ?? null;
        } else if (entry.answer !== undefined) {
          val = entry.answer;
          prob = entry.probability ?? entry.confidence ?? null;
        } else if (entry.value !== undefined) {
          val = entry.value;
          prob = entry.confidence ?? null;
        }
      }
      const ok = Array.isArray(expected) ? expected.includes(val) : val === expected;
      if (ok) correct++;
      detail[qk] = { val, prob, expected, ok };
    }
    rows.push({ id: tc.id, group: tc.group, status: res.status, ms, cost, correct, total, detail });
    console.log(
      `  ${tc.id}: ${correct}/${total} (${ms}ms) $${cost.toFixed(7)}`,
      JSON.stringify(detail),
    );
  }
  const times = rows.map((r) => r.ms).sort((a, b) => a - b);
  decisionBattery = {
    model: workingDecisionModel,
    score: `${rows.reduce((n, r) => n + r.correct, 0)}/${rows.reduce((n, r) => n + r.total, 0)}`,
    medianMs: times.length ? times[Math.floor(times.length / 2)] : null,
    p95Ms: times.length ? times[Math.ceil(times.length * 0.95) - 1] : null,
    usd: rows.reduce((n, r) => n + r.cost, 0),
    rows,
  };
}

// Part 2: ScaleDown Constrained Decoding Models on Group A
console.log("\n=== Part 2: ScaleDown CDM Tool-Call Benchmark (Group A) ===");
const pipTool = {
  type: "function",
  function: {
    name: "assign_pip",
    description:
      "Guide now, replace the escort with a conditional one, announce the next gravity change, or cancel. Include gravity only for guide_when.",
    parameters: {
      type: "object",
      properties: {
        task: {
          type: "string",
          enum: ["guide_now", "guide_when", "announce_change", "cancel"],
        },
        gravity: { type: "string", enum: ["earth", "mars", "moon", "zero"] },
      },
      required: ["task"],
      additionalProperties: false,
    },
  },
};

const cdmModels = ["scaledown/toolcall-fast", "scaledown/toolcall:free"];
const cdmResults = [];
const groupA = DECISION_CASES.filter((c) => c.group === "A");

for (const cm of cdmModels) {
  const rows = [];
  for (const tc of groupA) {
    if (totalUsd >= SPEND_CAP_USD) break;
    const msgs = [
      {
        role: "system",
        content:
          "You are Pip, a station guide. Call assign_pip ONLY for explicit action requests (guide_now, guide_when with gravity, announce_change, cancel). For directions, questions, or hypotheticals, emit no tool call.",
      },
      ...(tc.state.history || []).flatMap((h) => [
        ...(h.visitor ? [{ role: "user", content: h.visitor }] : []),
        ...(h.pip ? [{ role: "assistant", content: h.pip }] : []),
      ]),
      {
        role: "user",
        content: `Current gravity: ${tc.state.gravity}. Current plan: ${tc.state.plan}. Visitor: "${tc.state.visitor}"`,
      },
    ];
    const start = performance.now();
    try {
      const res = await fetch("https://openrouter.ai/api/v1/chat/completions", {
        method: "POST",
        headers: {
          Authorization: "Bearer " + key,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          model: cm,
          messages: msgs,
          tools: [pipTool],
          tool_choice: "auto",
          max_tokens: 128,
        }),
        signal: AbortSignal.timeout(20000),
      });
      const ms = Math.round(performance.now() - start);
      const body = await res.json().catch(() => ({}));
      const cost = body?.usage?.cost ?? 0;
      totalUsd += cost;
      const tcalls = body?.choices?.[0]?.message?.tool_calls ?? [];
      let gotTask = "reply_only";
      let gotGravity = undefined;
      if (tcalls.length === 1 && tcalls[0]?.function?.name === "assign_pip") {
        const args = JSON.parse(tcalls[0].function.arguments || "{}");
        gotTask = args.task;
        gotGravity = args.gravity;
      }
      const ok =
        res.ok &&
        gotTask === tc.expect.task &&
        (tc.expect.gravity === undefined || gotGravity === tc.expect.gravity);
      rows.push({
        id: tc.id,
        status: res.status,
        ms,
        cost,
        gotTask,
        gotGravity,
        expect: tc.expect,
        ok,
        err: res.ok ? null : JSON.stringify(body?.error ?? body).slice(0, 140),
      });
      console.log(
        `  ${cm} ${tc.id}: HTTP ${res.status} (${ms}ms) got=${gotTask}${gotGravity ? ":" + gotGravity : ""} exp=${tc.expect.task}${tc.expect.gravity ? ":" + tc.expect.gravity : ""} ok=${ok} $${cost}`,
      );
      if (!res.ok) {
        console.log("    err:", rows.at(-1).err);
        if (res.status >= 400) break;
      }
    } catch (err) {
      rows.push({ id: tc.id, error: String(err), ok: false });
      console.log(`  ${cm} ${tc.id}: ERROR`, String(err));
      break;
    }
  }
  const times = rows.map((r) => r.ms).filter(Boolean).sort((a, b) => a - b);
  cdmResults.push({
    model: cm,
    score: `${rows.filter((r) => r.ok).length}/${rows.length}`,
    medianMs: times.length ? times[Math.floor(times.length / 2)] : null,
    usd: rows.reduce((n, r) => n + (r.cost ?? 0), 0),
    rows,
  });
}

const keyAfter = await checkKey("AFTER");
writeFileSync(
  "data/bench-decisions.json",
  JSON.stringify(
    { keyBefore, keyAfter, totalUsd, probeLog, decisionBattery, cdmResults },
    null,
    2,
  ),
  { mode: 0o600 },
);
console.log("Saved data/bench-decisions.json");
