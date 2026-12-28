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
function available(e: Event) {
  if (e.field === "plan") return plan;
  return e.field === "predict" ? probe : tools[e.actor];
}
const fieldPrompts = {
  plan: "You are Pip. Reconsider your prediction based only on Anya's report. Use follow_up once. If a repeat can distinguish timing from motion, consider reversing the order. Keep your answer conversational.",
  invite:
    "You are Anya. You saw the skitter move closer while you stood still. Invite Pip to test stillness versus movement. State the order in current.evidence directly.",
  predict:
    "You are Pip. Use probe once. Predict the change from start to end of the moving interval alone. Choose a speed. On replication use the agreed speed from current.evidence and mention the new order. Say it to Anya in character.",
  review:
    "You are Anya. Your range readings will be spoken automatically. Add one brief thought, without figures, on what remains uncertain. Negative range_change_m means closer. Never infer a cause from a single pair.",
  reply:
    "You are Pip. Answer Anya based on what she just told you. Reconsider your earlier prediction. Say what you learned across both observations and finish for today.",
};
function history(actor: Actor) {
  const file = "data/" + save + "-" + actor + ".jsonl";
  return existsSync(file)
    ? readFileSync(file, "utf8")
        .trim()
        .split("\n")
        .slice(-16)
        .map((line) => JSON.parse(line))
    : [];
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
let count = 0;
async function infer(e: Event, signal: AbortSignal) {
  const tool = available(e);
  const instruction = e.field
    ? fieldPrompts[e.field] +
      " Speak naturally under 150 characters, no labels or private visitor details. Include speech in tool arguments. Current text is your colleague speaking."
    : e.social
      ? "Speak directly to your colleague in one short sentence under 130 characters. No narration, labels, tools, or private visitor details. " +
        [
          "",
          "Tell Pip the skitter moved current.observed_m metres towards you. This measures displacement. Never describe it as the final distance between you.",
          "Anya just said current.text. Ask her one specific scientific question about the skitter based on her report. You did not observe the approach.",
          "Pip just asked current.text. You recorded displacement alone. Admit when evidence is missing and propose a practical follow-up experiment.",
        ][e.social]
      : e.sample
        ? "Anya, the current.sample field is your own new measurement, in metres and seconds. Reply ONLY in plain spoken English. No tools or markup. For sample 1 report the distance and request a gravity change. For sample 2 the study is complete. Compare measured distances numerically naming both gravity modes, state a tentative interpretation and a limitation."
        : "Use one tool OR words. Never claim an action before confirmation.";
  const messages = [
    {
      role: "system",
      content:
        "You are " +
        (e.field
          ? e.actor === "pip"
            ? "Pip, a playful station guide with a taste for tiny experiments."
            : "Anya, an observant field biologist who cares about animal welfare."
          : e.sample
            ? "Anya, a careful field biologist studying skitter motion."
            : identity[e.actor]) +
        " Speak in at most two short sentences. Only know personal history below and your current perception. Old plans are historical. Current plan overrides them. You cannot set gravity. " +
        instruction,
    },
    {
      role: "user",
      content: JSON.stringify({
        personalHistory: history(e.actor)
          .map((row) => row.fact)
          .filter(
            (fact) =>
              (!e.social && !e.field) ||
              fact.interpretation ||
              fact.prediction ||
              fact.follow_up ||
              fact.from ||
              fact.to ||
              fact.observed ||
              fact.measured,
          ),
        current: e,
      }),
    },
  ];
  if (fake) return fixture(e);
  if (++count > 40) throw Error("Run limit");
  const meta = { actor: e.actor, id: e.id, model, call: count };
  journal("calls", { ...meta, phase: "start" });
  const start = performance.now();
  let status = 0,
    usage,
    actual,
    generation;
  try {
    const res = await fetch("https://openrouter.ai/api/v1/chat/completions", {
      method: "POST",
      headers: {
        Authorization: "Bearer " + key,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        model,
        messages,
        max_tokens: 512,
        temperature: 0.2,
        tool_choice: requiresTool(e) ? "required" : undefined,
        tools:
          e.sample || e.social || (e.field && !requiresTool(e))
            ? undefined
            : [{ type: "function", function: tool }],
      }),
      signal: AbortSignal.any([signal, AbortSignal.timeout(35000)]),
      redirect: "error",
    });
    status = res.status;
    const data = await res.json();
    usage = data.usage;
    actual = data.model;
    generation = data.id;
    if (!res.ok || data.choices?.[0]?.finish_reason === "length")
      throw Error("Provider failure");
    return data.choices[0].message;
  } finally {
    journal("calls", {
      ...meta,
      phase: "end",
      status,
      actual,
      generation,
      usage,
      ms: Math.round(performance.now() - start),
      aborted: signal.aborted,
    });
  }
}
export async function decide(e: Event, signal: AbortSignal) {
  const allowed = available(e);
  let action: unknown,
    speech = "",
    requested = false;
  const executor = new ToolExecutor();
  executor.register(allowed.name, async (args) => {
    action = args;
    return { success: true, content: "Proposed only" };
  });
  // One provider step. Godot supplies the result asynchronously, never a second inference here.
  const adapter: LLMAdapter = {
    getModels: () => [],
    getProviders: () => [],
    testConnection: async () => ({ ok: false, message: "Game only" }),
    async *streamChat() {
      throw Error("Use tools");
    },
    async *streamChatWithTools() {
      const response = await infer(e, signal);
      if (response.tool_calls?.length) {
        const [call] = response.tool_calls;
        if (
          e.social ||
          (e.field && !requiresTool(e)) ||
          e.sample ||
          response.tool_calls.length !== 1 ||
          call.function.name !== allowed.name
        )
          throw Error("Invalid action");
        requested = true;
        yield {
          type: "tool-call",
          call: {
            id: call.id,
            name: allowed.name,
            args: JSON.parse(call.function.arguments),
          },
        };
      } else {
        if (/<\/?(?:call|tool|function)/i.test(response.content))
          throw Error("Unexpected markup");
        yield {
          type: "text-delta",
          text: response.content.trim().slice(0, 500),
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
  for await (const part of loop.run(session, [], [allowed], signal)) {
    if (part.type === "text-delta") speech += part.text;
  }
  if (requested ? !action : !speech) throw Error("Invalid response");
  return action ? { tool: allowed.name, args: action } : { speech };
}
