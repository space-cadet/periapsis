import { appendFileSync, mkdirSync, readFileSync, existsSync } from "node:fs";
import { parseEnv } from "node:util";
import { AgentLoop } from "../../super-chat/src/core/AgentLoop";
import { ToolExecutor } from "../../super-chat/src/core/ToolExecutor";
import type {
  LLMAdapter,
  ToolDefinition,
} from "../../super-chat/src/core/types";

export const mode = process.argv[2] ?? "play";
if (!["play", "test", "live"].includes(mode))
  throw Error("Expected play, test or live");
const fake = mode === "test";
const key = fake
  ? ""
  : parseEnv(readFileSync("../.env.local", "utf8")).OPENROUTER_API_KEY;
if (!fake && !key) throw Error("Missing local OpenRouter credential");
export const model =
  process.env.ASTERION_MODEL || "~deepseek/deepseek-flash-latest";
export const fastModel =
  process.env.ASTERION_FAST_MODEL || "google/gemma-4-26b-a4b-it";
export const jevModel =
  process.env.ASTERION_JEV_MODEL || "~typesafe/jev-latest";
export const jevEnabled = (process.env.ASTERION_JEV ?? "1") !== "0";
export const reasoningEffort = process.env.ASTERION_REASONING ?? "none";
export const maxTokens = Number(process.env.ASTERION_MAX_TOKENS || 1024);
export const callLimit = Number(process.env.ASTERION_CALL_LIMIT || 40);
const modelQuirks = new Map<
  string,
  { omitTemp?: boolean; reasoning?: string | null }
>();
function getQuirks(name: string) {
  let q = modelQuirks.get(name);
  if (!q) {
    q = /^(?:openai\/gpt-6|anthropic\/claude-haiku-5)/.test(name)
      ? { omitTemp: true }
      : {};
    modelQuirks.set(name, q);
  }
  return q;
}
export const run = crypto.randomUUID();
export const save =
  mode === "play"
    ? process.env.ASTERION_SAVE || "default"
    : process.env.EXPERIMENT_ID
      ? "trial-" + process.env.EXPERIMENT_ID
      : run;
if (!/^[a-zA-Z0-9_-]{1,64}$/.test(save)) throw Error("Invalid save name");
mkdirSync("data", { recursive: true, mode: 0o700 });
export const journal = (file: string, entry: object) =>
  appendFileSync(
    "data/" + file + ".jsonl",
    JSON.stringify({ run, time: new Date(), ...entry }) + "\n",
    { mode: 0o600 },
  );
export const identity = {
  pip: "Pip, a cheerful tracked guide who can hover over stairs. The observation gallery is up the broad stairs on the right from arrivals. Resolve references from our conversation. Use assign_pip for requests to lead there, including revisions to a current escort. For directions alone reply in words.",
  anya: "Anya, a curious, cautious field biologist studying the juvenile skitter. For a gravity study use observe to measure motion. With one sample ask the visitor to change gravity. Compare two samples, consider confounds and revise your hypothesis. Never invent data.",
};
export type Actor = keyof typeof identity;
export type Neighbor = {
  id: string;
  name: string;
  kind: string;
  role: string;
  distance_m?: number;
  status?: string;
};
type Event = {
  actor: Actor;
  id: number;
  gravity: string;
  plan: string;
  text: string;
  tick: number;
  sample?: object;
  social?: number;
  field?: "plan" | "invite" | "predict" | "review" | "reply";
  observed_m?: number;
  evidence?: Record<string, unknown>;
  neighborhood?: Neighbor[];
  live_state?: string;
};
const tools: Record<Actor, ToolDefinition> = {
  pip: {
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
  anya: {
    name: "observe",
    description:
      "Begin a two-condition skitter motion study here. Wait for observations before interpreting.",
    parameters: { type: "object", properties: {}, additionalProperties: false },
  },
};
const probe: ToolDefinition = {
  name: "probe",
  description:
    "Choose a slow or brisk sweep for comparison with a still interval. Predict how the skitter's distance from Anya will change during the sweep. Tell her your choice and prediction.",
  parameters: {
    type: "object",
    properties: {
      motion: { type: "string", enum: ["slow", "brisk"] },
      expect: { type: "string", enum: ["closer", "farther", "unchanged"] },
      speech: {
        type: "string",
        description: "Your short spoken reply to Anya, in character.",
      },
    },
    required: ["motion", "expect"],
    additionalProperties: false,
  },
};
const plan: ToolDefinition = {
  name: "follow_up",
  description:
    "Decide whether to let the skitter rest or schedule one replication with the same speed and reversed order. Tell Anya your reaction and choice.",
  parameters: {
    type: "object",
    properties: {
      next: { type: "string", enum: ["reverse", "rest"] },
      speech: {
        type: "string",
        description: "Your short spoken reply to Anya, in character.",
      },
    },
    required: ["next"],
    additionalProperties: false,
  },
};
function requiresTool(e: Event) {
  return e.field === "predict" || e.field === "plan";
}
function availableList(e: Event): ToolDefinition[] {
  if (e.field === "plan") return [plan];
  if (e.field === "predict") return [probe];
  const ids = (e.neighborhood ?? []).map((n) => n.id);
  if (e.actor === "pip") {
    if (!ids.length) return [tools.pip];
    return [
      {
        name: "assign_pip",
        description:
          "Guide to a resident, creature, or place in your neighborhood now, replace the escort with a conditional one, announce the next gravity change, or cancel. Include target when a destination is named; include gravity only for guide_when.",
        parameters: {
          type: "object",
          properties: {
            task: {
              type: "string",
              enum: ["guide_now", "guide_when", "announce_change", "cancel"],
            },
            target: { type: "string", enum: ids },
            gravity: { type: "string", enum: ["earth", "mars", "moon", "zero"] },
          },
          required: ["task"],
          additionalProperties: false,
        },
      },
    ];
  }
  const list: ToolDefinition[] = [tools.anya];
  if (ids.length) {
    list.push({
      name: "lead_to",
      description:
        "Walk the visitor to a resident, creature, or place in your neighborhood. Include when_gravity only if they asked to wait for a specific gravity.",
      parameters: {
        type: "object",
        properties: {
          target: { type: "string", enum: ids },
          when_gravity: {
            type: "string",
            enum: ["earth", "mars", "moon", "zero"],
          },
        },
        required: ["target"],
        additionalProperties: false,
      },
    });
    list.push({
      name: "cancel_guide",
      description: "Cancel your current escort or waiting guide task.",
      parameters: { type: "object", properties: {}, additionalProperties: false },
    });
  }
  return list;
}
function history(actor: Actor) {
  const file = "data/" + save + "-" + actor + ".jsonl";
  if (!existsSync(file)) return [];
  const rows = readFileSync(file, "utf8")
    .trim()
    .split("\n")
    .filter(Boolean)
    .map((line) => JSON.parse(line));
  const durable = rows.filter((r) => r.kind === "durable").slice(-12);
  const recent = rows.filter((r) => r.kind !== "durable").slice(-16);
  const seen = new Set<string>();
  const merged = [];
  for (const row of [...durable, ...recent]) {
    const sig = JSON.stringify(row.fact);
    if (seen.has(sig)) continue;
    seen.add(sig);
    merged.push(row);
  }
  return merged;
}
function getFilteredHistory(e: Event) {
  return history(e.actor)
    .map((row) => row.fact)
    .filter(
      (fact) =>
        fact &&
        ((!e.social && !e.field) ||
          fact.interpretation ||
          fact.prediction ||
          fact.follow_up ||
          fact.from ||
          fact.to ||
          fact.observed ||
          fact.measured ||
          fact.remembered),
    );
}
function fixture(e: Event) {
  if (e.field === "plan")
    return {
      tool_calls: [
        {
          id: "follow",
          function: {
            name: "follow_up",
            arguments: JSON.stringify({
              next: "reverse",
              speech: "Let us reverse the order.",
            }),
          },
        },
      ],
    };
  if (e.field === "predict")
    return {
      tool_calls: [
        {
          id: "choice",
          function: {
            name: "probe",
            arguments: JSON.stringify({
              motion: e.gravity === "moon" ? "slow" : "brisk",
              expect: "closer",
              speech: "I think it will come closer.",
            }),
          },
        },
      ],
    };
  if (e.field)
    return {
      content: {
        invite: "Pip, try moving after a still interval.",
        review: "I recorded two distances.",
        reply: "I will reconsider.",
      }[e.field],
    };
  if (e.social)
    return {
      content: [
        "",
        "Pip, the skitter approached me by " + e.observed_m + " metres.",
        "Anya, could the skitter be responding to stillness?",
        "Let's repeat it while walking.",
      ][e.social],
    };
  if (e.text.includes("nickname")) return { content: "Unknown." };
  if (e.sample)
    return {
      content:
        e.gravity === "earth"
          ? "Motion recorded. Please change gravity."
          : "Earth and Moon both measured 0.657 m.",
    };
  const task = e.text.includes("there")
    ? { task: "guide_now" }
    : e.text.includes("lunar")
      ? { task: "guide_when", gravity: "moon" }
      : e.text.includes("Cancel")
        ? { task: "cancel" }
        : null;
  if (!task && e.actor === "pip")
    return { content: "The gallery is upstairs, Cedar." };
  return {
    tool_calls: [
      {
        id: "fixture",
        function: {
          name: tools[e.actor].name,
          arguments: JSON.stringify(task ?? {}),
        },
      },
    ],
  };
}
function systemPrompt(actor: Actor) {
  const shared =
    " Speak naturally in 1-2 short sentences of plain English under 150 characters. Never invent data, emit markup/tags, cite internal field names, or share private visitor details with colleagues. You cannot set gravity. Report ONLY the live gravity and physical state in CURRENT LIVE STATE. Never roleplay or pretend to perform unsupported movements like spinning, circling, dancing, or flipping. Use a provided tool when an action is requested or required; never claim an action before confirmation. Current state overrides older plans.";
  return actor === "pip"
    ? "You are Pip, a cheerful tracked station guide who can hover over stairs and enjoys tiny experiments. The observation gallery is up the broad stairs on the right from arrivals." +
        shared
    : "You are Anya, a curious, cautious field biologist studying the juvenile skitter and caring about animal welfare." +
        shared +
        " Never infer cause from a single pair of observations; distinguish displacement from signed range change.";
}
function formatWindow(label: string, raw: unknown) {
  if (!raw || typeof raw !== "object") return label + ": unavailable";
  const w = raw as Record<string, number>;
  const delta = Number(w.range_change_m ?? 0);
  const dir =
    Math.abs(delta) < 0.01
      ? "unchanged"
      : `${Math.abs(delta).toFixed(2)} m ${delta < 0 ? "closer" : "farther"}`;
  return `${label} (${w.seconds}s): start ${w.start_m} m, end ${w.end_m} m, range change ${dir}, total displacement ${w.displacement_m} m`;
}
function currentPrompt(e: Event, unsupportedAction = false) {
  const ev = e.evidence ?? {};
  const lines = [
    `Current gravity: ${e.gravity}.`,
    `Current plan: ${e.plan}.`,
  ];
  if (e.field) {
    if (e.text) lines.push(`Your colleague just said: "${e.text}".`);
    if (e.field === "invite") {
      lines.push(
        `You noticed the skitter moved ${ev.approach_m ?? "unknown"} m closer while you stood still.`,
        `Proposed window order: ${ev.order ?? "still then moving"}.`,
        "Task: Invite Pip to test stillness versus movement and state the proposed order directly.",
      );
    } else if (e.field === "predict") {
      lines.push(
        `Agreed speed (for replications): ${ev.agreed_speed || "none yet — choose slow or brisk"}.`,
        `Window order: ${ev.order ?? "still then moving"}.`,
        "Task: Call probe once. Predict how the skitter's distance from Anya will change from start to end of the moving interval alone. On replication keep the agreed speed and mention the reversed order. Put your short spoken reply to Anya in speech.",
      );
    } else if (e.field === "review") {
      const windows = (ev.windows ?? {}) as Record<string, unknown>;
      lines.push(
        `First window: ${ev.first_window ?? "still"}. Pip's moving speed: ${ev.motion ?? "unknown"}.`,
        "Pip performed the moving sweep while you stood still observing.",
        formatWindow("Pip's still window", windows.still),
        formatWindow("Pip's moving window", windows.moving),
        "Task: The distance readings will be spoken automatically before your reply. Add one brief spoken thought on what remains uncertain, without repeating distance figures in metres. Do not infer a cause from a single pair. Refer to Pip's movement as 'your motion', not 'my motion'.",
      );
    } else if (e.field === "plan") {
      lines.push(
        "Task: Reconsider your prediction based only on Anya's report. Call follow_up once: reverse to repeat with the same speed and reversed order if timing could explain the result, or rest otherwise. Put your short spoken reply to Anya in speech.",
      );
    } else {
      lines.push(
        "Task: Answer Anya based on what she just told you, reconsider your earlier prediction, state what you learned across both observations, and wrap up for today.",
      );
    }
    return lines.join("\n");
  }
  if (e.social) {
    if (e.social === 1) {
      lines.push(
        `Observed skitter displacement toward you: ${e.observed_m ?? "unknown"} m (this is movement distance, NOT final separation).`,
        "Task: Speak directly to Pip in one short sentence under 130 characters reporting how far the skitter moved toward you.",
      );
    } else if (e.social === 2) {
      lines.push(
        `Anya just said: "${e.text}".`,
        "Task: Speak directly to Anya in one short sentence under 130 characters asking one specific scientific question about the skitter based on her report. You did not observe the approach.",
      );
    } else {
      lines.push(
        `Pip just asked: "${e.text}".`,
        "Task: Speak directly to Pip in one short sentence under 130 characters. You recorded displacement alone; admit when evidence is missing and propose a practical follow-up experiment.",
      );
    }
    return lines.join("\n");
  }
  if (e.sample) {
    lines.push(
      `New measurement recorded: ${JSON.stringify(e.sample)}.`,
      "Task: Reply only in plain spoken English (no tools or markup). For sample 1, report the distance and ask the visitor to change gravity. For sample 2, compare both measured distances numerically naming both gravity modes, give a tentative interpretation, and state a limitation.",
    );
    return lines.join("\n");
  }
  if (e.live_state) {
    lines.push(e.live_state);
  }
  if (e.neighborhood?.length) {
    lines.push("In your neighborhood (you can guide the visitor to any of these):");
    for (const n of e.neighborhood) {
      const extra = n.kind !== "place" && n.status ? `, ${n.status}` : "";
      lines.push(
        `- ${n.name} (id: ${n.id}): ${n.role}, ${n.distance_m ?? "?"} m away${extra}.`,
      );
    }
  }
  if (unsupportedAction) {
    lines.push(
      "The visitor asked for a movement or control you cannot perform. Politely decline in 1-2 short sentences, be truthful about your actual current gravity and physical state above, and mention what you can do.",
    );
  }
  lines.push(
    `Visitor says: "${e.text}".`,
    e.actor === "pip"
      ? "Task: Resolve references from history. Use assign_pip for requests to lead to any neighbor or place (include target when named), revisions, gravity announcements, or cancellations. For directions alone reply in words."
      : "Task: For a gravity study use observe to begin measuring motion. To walk the visitor to a neighbor or place use lead_to (optional when_gravity). To stop an escort use cancel_guide. Otherwise reply in character.",
  );
  return lines.join("\n");
}
class RecoverableError extends Error {
  constructor(
    public code: string,
    message: string,
  ) {
    super(message);
  }
}
let count = 0;
type JevResult = {
  needsActionProb: number;
  action: string;
  task: string;
  target: string;
  gravity: string;
  rememberProb: number;
  unsupportedActionProb: number;
  replyComplexity: string;
  complexityConf: number;
};
async function jevDecide(
  e: Event,
  filteredHistory: unknown[],
  signal: AbortSignal,
): Promise<JevResult | null> {
  if (++count > callLimit) return null;
  const targetCriteria: Record<string, string> = {
    none: "No specific destination named",
  };
  if (e.neighborhood?.length) {
    for (const n of e.neighborhood) {
      targetCriteria[n.id] = `${n.name} (${n.role})`;
    }
  } else {
    targetCriteria.gallery =
      "Observation Gallery (upper deck overlooking planet and moon)";
  }
  const questions: Record<string, unknown> =
    e.actor === "pip"
      ? {
          needs_action: {
            type: "noul",
            instructions:
              "Is the visitor explicitly instructing Pip to execute, revise, or cancel an action (guide to a destination, wait for gravity, announce gravity change, or cancel), rather than asking a question, hypothetical, or directions?",
          },
          task: {
            type: "choice",
            instructions: "Which Pip action best matches the visitor utterance?",
            criteria: {
              reply_only: "Directions, information, small talk, or hypothetical",
              guide_now:
                "Explicit request to lead/escort to a person, creature, or place now",
              guide_when:
                "Request to lead/escort only when a named gravity is set",
              announce_change: "Request to call out the next gravity change",
              cancel: "Request to stop/cancel the current escort or plan",
            },
          },
          target: {
            type: "choice",
            instructions:
              "Which destination in Pip's neighborhood does the visitor want to be guided to?",
            criteria: targetCriteria,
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
          remember: {
            type: "noul",
            instructions:
              "Did the visitor share a durable personal fact worth remembering (such as a name, nickname, or preference)?",
          },
          unsupported_action: {
            type: "noul",
            instructions:
              "Is the visitor asking this resident to perform a physical trick, arbitrary movement, or station control they cannot do (such as moving in circles, spinning, dancing, doing a flip, jumping on command, or changing station gravity)?",
          },
          reply_complexity: {
            type: "choice",
            instructions:
              "If Pip responds in words, how complex is the reply?",
            criteria: {
              simple:
                "Short greeting, nickname recall, directions, or simple confirmation",
              complex:
                "Scientific reasoning, multi-step explanation, or nuanced comparison",
            },
          },
        }
      : {
          needs_action: {
            type: "noul",
            instructions:
              "Is the visitor explicitly instructing Anya to execute, revise, or cancel an action (begin observing the skitter, guide the visitor to someone/somewhere, wait for gravity, or cancel), rather than asking a question or small talk?",
          },
          action: {
            type: "choice",
            instructions: "Which Anya action best matches the visitor utterance?",
            criteria: {
              reply_only: "Question, information, small talk, or hypothetical",
              observe:
                "Begin observing/studying the juvenile skitter's movement",
              guide_now:
                "Explicit request to walk/lead the visitor to a person, creature, or place now",
              guide_when:
                "Request to lead the visitor only when a named gravity is set",
              cancel: "Stop/cancel the current escort or waiting task",
            },
          },
          target: {
            type: "choice",
            instructions:
              "Which destination in Anya's neighborhood does the visitor want to be guided to?",
            criteria: targetCriteria,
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
          remember: {
            type: "noul",
            instructions:
              "Did the visitor share a durable personal fact or noteworthy observation worth remembering long-term?",
          },
          unsupported_action: {
            type: "noul",
            instructions:
              "Is the visitor asking this resident to perform a physical trick, arbitrary movement, or station control they cannot do (such as moving in circles, spinning, dancing, doing a flip, jumping on command, or changing station gravity)?",
          },
          reply_complexity: {
            type: "choice",
            instructions:
              "If Anya responds in words, how complex is the reply?",
            criteria: {
              simple:
                "Short greeting, unknown nickname reply, or simple fact check",
              complex:
                "Scientific analysis, hypothesis discussion, or multi-sample comparison",
            },
          },
        };
  const meta = {
    kind: "decision",
    actor: e.actor,
    id: e.id,
    model: jevModel,
    call: count,
  };
  const start = performance.now();
  let status = 0,
    usage,
    actual,
    generation,
    err: string | undefined;
  journal("calls", { ...meta, phase: "start" });
  try {
    const res = await fetch("https://openrouter.ai/api/v1/decisions", {
      method: "POST",
      headers: {
        Authorization: "Bearer " + key,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        model: jevModel,
        state: {
          actor: e.actor,
          gravity: e.gravity,
          plan: e.plan,
          neighborhood: e.neighborhood ?? [],
          history: filteredHistory,
          visitor: e.text,
        },
        questions,
      }),
      signal: AbortSignal.any([signal, AbortSignal.timeout(10000)]),
      redirect: "error",
    });
    status = res.status;
    const data = await res.json().catch(() => ({}));
    usage = data?.usage;
    actual = data?.model;
    generation = data?.id;
    if (!res.ok) {
      err = String(data?.error?.message || `HTTP ${status}`).slice(0, 140);
      return null;
    }
    const ans = (data?.answers ?? data?.results ?? {}) as Record<
      string,
      Record<string, unknown>
    >;
    const noul = (k: string) =>
      typeof ans[k]?.noul === "number" ? (ans[k].noul as number) : 0;
    const choice = (k: string) =>
      typeof ans[k]?.choice === "string" ? (ans[k].choice as string) : "";
    const conf = (k: string) =>
      typeof ans[k]?.confidence === "number"
        ? (ans[k].confidence as number)
        : 0;
    return {
      needsActionProb: noul("needs_action"),
      action: choice("action"),
      task: choice("task"),
      target: choice("target"),
      gravity: choice("gravity"),
      rememberProb: noul("remember"),
      unsupportedActionProb: noul("unsupported_action"),
      replyComplexity: choice("reply_complexity"),
      complexityConf: conf("reply_complexity"),
    };
  } catch (eCaught) {
    err = String(eCaught).slice(0, 140);
    return null;
  } finally {
    journal("calls", {
      ...meta,
      phase: "end",
      status,
      actual,
      generation,
      cached_tokens: usage?.prompt_tokens_details?.cached_tokens ?? 0,
      reasoning_tokens: 0,
      retries: 0,
      err,
      usage,
      ms: Math.round(performance.now() - start),
      aborted: signal.aborted,
    });
  }
}
async function infer(
  e: Event,
  signal: AbortSignal,
  opts: {
    attemptMaxTokens?: number;
    retryHint?: string;
    attempt?: number;
    modelOverride?: string;
    disableTools?: boolean;
    unsupportedAction?: boolean;
    filteredHistory?: unknown[];
  } = {},
) {
  const allowedList = availableList(e);
  const filteredHistory = opts.filteredHistory ?? getFilteredHistory(e);
  const messages: Array<{ role: string; content: string }> = [
    { role: "system", content: systemPrompt(e.actor) },
    {
      role: "user",
      content:
        "Personal history (oldest to newest):\n" +
        JSON.stringify(filteredHistory),
    },
    { role: "user", content: currentPrompt(e, opts.unsupportedAction) },
  ];
  if (opts.retryHint) {
    messages.push({ role: "user", content: opts.retryHint });
  }
  if (fake) return fixture(e);
  if (++count > callLimit) throw Error("Run limit");
  const activeModel = opts.modelOverride ?? model;
  const meta = { actor: e.actor, id: e.id, model: activeModel, call: count };
  const useTools =
    !opts.disableTools &&
    !(e.sample || e.social || (e.field && !requiresTool(e)));
  const quirks = getQuirks(activeModel);
  let activeReasoning: string | null =
    quirks.reasoning !== undefined
      ? quirks.reasoning
      : reasoningEffort === "default"
        ? null
        : reasoningEffort;
  let omitTemp = Boolean(quirks.omitTemp);
  const start = performance.now();
  let status = 0,
    usage,
    actual,
    generation,
    finish_reason,
    retries = opts.attempt ?? 0,
    err: string | undefined;
  journal("calls", { ...meta, phase: "start" });
  try {
    for (let compatTry = 0; compatTry < 3; compatTry++) {
      const payload: Record<string, unknown> = {
        model: activeModel,
        messages,
        max_tokens: opts.attemptMaxTokens ?? maxTokens,
        tool_choice: useTools && requiresTool(e) ? "required" : undefined,
        tools: useTools
          ? allowedList.map((fn) => ({ type: "function", function: fn }))
          : undefined,
      };
      if (!omitTemp) payload.temperature = 0.2;
      if (activeReasoning !== null)
        payload.reasoning = { effort: activeReasoning };
      const res = await fetch("https://openrouter.ai/api/v1/chat/completions", {
        method: "POST",
        headers: {
          Authorization: "Bearer " + key,
          "Content-Type": "application/json",
        },
        body: JSON.stringify(payload),
        signal: AbortSignal.any([signal, AbortSignal.timeout(35000)]),
        redirect: "error",
      });
      status = res.status;
      const data = await res.json();
      if (status === 400 && compatTry < 2) {
        const msgText = JSON.stringify(data?.error ?? data).toLowerCase();
        if (
          activeReasoning !== null &&
          /reasoning|effort|unsupported/.test(msgText)
        ) {
          activeReasoning = activeReasoning === "none" ? "minimal" : null;
          modelQuirks.set(activeModel, { omitTemp, reasoning: activeReasoning });
          retries++;
          continue;
        }
        if (!omitTemp && /temperature/.test(msgText)) {
          omitTemp = true;
          modelQuirks.set(activeModel, { omitTemp, reasoning: activeReasoning });
          retries++;
          continue;
        }
      }
      usage = data.usage;
      actual = data.model;
      generation = data.id;
      finish_reason = data.choices?.[0]?.finish_reason;
      if (!res.ok) {
        const detail =
          data?.error?.message || `HTTP ${status}`;
        err = String(detail).slice(0, 140);
        if (status === 401 || status === 402 || status === 403)
          throw Error(`Auth/billing HTTP ${status}: ${err}`);
        throw Error(`Provider HTTP ${status}: ${err}`);
      }
      if (finish_reason === "length") {
        err = "length";
        throw new RecoverableError("length", "Response truncated at length");
      }
      return data.choices[0].message;
    }
    err = "compat_exhausted";
    throw Error("Provider parameter compatibility failed");
  } catch (eCaught) {
    if (!err && eCaught instanceof Error) err = eCaught.message.slice(0, 140);
    throw eCaught;
  } finally {
    journal("calls", {
      ...meta,
      phase: "end",
      status,
      actual,
      generation,
      finish_reason,
      reasoning_tokens:
        usage?.completion_tokens_details?.reasoning_tokens ?? 0,
      cached_tokens: usage?.prompt_tokens_details?.cached_tokens ?? 0,
      retries,
      err,
      usage,
      ms: Math.round(performance.now() - start),
      aborted: signal.aborted,
    });
  }
}
export async function decide(e: Event, signal: AbortSignal) {
  const allowedList = availableList(e);
  const allowedIds = (e.neighborhood ?? []).map((n) => n.id);
  const filteredHistory = getFilteredHistory(e);
  let modelOverride: string | undefined;
  let disableTools = false;
  let unsupportedAction = false;
  if (!fake && jevEnabled && !e.field && !e.social && !e.sample) {
    const jev = await jevDecide(e, filteredHistory, signal);
    if (signal.aborted) throw Error("Aborted");
    if (jev) {
      if (jev.unsupportedActionProb >= 0.55) {
        unsupportedAction = true;
        modelOverride = model;
        disableTools = true;
      } else {
        if (jev.rememberProb >= 0.65 && e.text.trim().length > 0) {
          journal(save + "-" + e.actor, {
            kind: "durable",
            actor: e.actor,
            tick: e.tick,
            fact: { remembered: e.text },
          });
        }
        const hasTgt =
          jev.target !== "" &&
          jev.target !== "none" &&
          (!allowedIds.length || allowedIds.includes(jev.target));
        const badTgt =
          jev.target !== "" &&
          jev.target !== "none" &&
          allowedIds.length > 0 &&
          !allowedIds.includes(jev.target);
        if (e.actor === "pip" && jev.needsActionProb >= 0.7) {
          if (["announce_change", "cancel"].includes(jev.task)) {
            return { tool: "assign_pip", args: { task: jev.task } };
          }
          if (jev.task === "guide_now" && !badTgt) {
            const args: Record<string, string> = { task: "guide_now" };
            if (hasTgt) args.target = jev.target;
            return { tool: "assign_pip", args };
          }
          if (
            jev.task === "guide_when" &&
            !badTgt &&
            ["earth", "mars", "moon", "zero"].includes(jev.gravity)
          ) {
            const args: Record<string, string> = {
              task: "guide_when",
              gravity: jev.gravity,
            };
            if (hasTgt) args.target = jev.target;
            return { tool: "assign_pip", args };
          }
        }
        if (e.actor === "anya" && jev.needsActionProb >= 0.7) {
          if (jev.action === "observe" && e.plan !== "studying skitter") {
            return { tool: "observe", args: {} };
          }
          if (jev.action === "guide_now" && hasTgt) {
            return { tool: "lead_to", args: { target: jev.target } };
          }
          if (
            jev.action === "guide_when" &&
            hasTgt &&
            ["earth", "mars", "moon", "zero"].includes(jev.gravity)
          ) {
            return {
              tool: "lead_to",
              args: { target: jev.target, when_gravity: jev.gravity },
            };
          }
          if (jev.action === "cancel") {
            return { tool: "cancel_guide", args: {} };
          }
        }
        if (jev.replyComplexity === "simple" && jev.complexityConf >= 0.7) {
          modelOverride = fastModel;
          disableTools = true;
        } else if (jev.needsActionProb < 0.3) {
          disableTools = true;
        }
      }
    }
  }
  const maxAttempts = fake ? 1 : 2;
  const toolNames = allowedList.map((t) => t.name).join(" or ");
  let retryHint: string | undefined;
  let attemptMaxTokens: number | undefined;
  let lastError: unknown;
  for (let attempt = 0; attempt < maxAttempts; attempt++) {
    let action: unknown,
      chosenTool = "",
      speech = "",
      requested = false;
    const executor = new ToolExecutor();
    for (const def of allowedList) {
      executor.register(def.name, async (args) => {
        chosenTool = def.name;
        action = args;
        return { success: true, content: "Proposed only" };
      });
    }
    // One provider step. Godot supplies the result asynchronously, never a second inference here.
    const adapter: LLMAdapter = {
      getModels: () => [],
      getProviders: () => [],
      testConnection: async () => ({ ok: false, message: "Game only" }),
      async *streamChat() {
        throw Error("Use tools");
      },
      async *streamChatWithTools() {
        const response = await infer(e, signal, {
          attemptMaxTokens,
          retryHint,
          attempt,
          modelOverride: attempt === 0 ? modelOverride : undefined,
          disableTools: attempt === 0 ? disableTools : (unsupportedAction ? true : false),
          unsupportedAction,
          filteredHistory,
        });
        if (response.tool_calls?.length) {
          const [call] = response.tool_calls;
          const matched = allowedList.find((t) => t.name === call.function.name);
          if (
            e.social ||
            (e.field && !requiresTool(e)) ||
            e.sample ||
            response.tool_calls.length !== 1 ||
            !matched
          )
            throw new RecoverableError("bad_tool", "Invalid action");
          let parsedArgs: unknown;
          try {
            parsedArgs = JSON.parse(call.function.arguments);
          } catch {
            throw new RecoverableError("bad_json", "Malformed tool JSON");
          }
          requested = true;
          yield {
            type: "tool-call",
            call: {
              id: call.id,
              name: matched.name,
              args: parsedArgs as Record<string, unknown>,
            },
          };
        } else {
          if (requiresTool(e))
            throw new RecoverableError(
              "missing_tool",
              `Expected tool call ${toolNames}`,
            );
          const text = String(response.content ?? "").trim();
          if (/<\/?(?:call|tool|function)/i.test(text))
            throw new RecoverableError("markup", "Unexpected markup");
          yield {
            type: "text-delta",
            text: text.slice(0, 500),
          };
        }
      },
    };
    const loop = new AgentLoop({
      llmAdapter: adapter,
      toolExecutor: executor,
      maxSteps: 1,
      autoApply: true,
    });
    const session = {
      id: save + "-" + e.actor,
      title: e.actor,
      messages: [],
      createdAt: 0,
      updatedAt: 0,
    };
    try {
      for await (const part of loop.run(session, [], allowedList, signal)) {
        if (part.type === "text-delta") speech += part.text;
      }
      if (requested ? !action : !speech)
        throw new RecoverableError("empty", "Invalid response");
      return action ? { tool: chosenTool, args: action } : { speech };
    } catch (error) {
      lastError = error;
      if (
        signal.aborted ||
        attempt + 1 >= maxAttempts ||
        !(error instanceof RecoverableError)
      )
        throw error;
      if (error.code === "length") {
        attemptMaxTokens = Math.max(maxTokens * 2, 1536);
        retryHint =
          "Keep your answer very concise (1-2 short sentences) and complete the response immediately.";
      } else if (error.code === "missing_tool" || error.code === "bad_tool") {
        retryHint = `You must call one of: ${toolNames} with valid JSON arguments matching its schema.`;
      } else if (error.code === "bad_json") {
        retryHint = `Retry calling ${toolNames} with strictly valid JSON arguments.`;
      } else if (error.code === "markup") {
        retryHint =
          "Reply ONLY in plain spoken English with no XML/HTML/tool tags.";
      } else {
        retryHint =
          "Provide a concise non-empty spoken reply or the required tool call.";
      }
    }
  }
  throw lastError;
}
