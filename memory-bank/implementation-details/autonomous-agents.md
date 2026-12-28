# Autonomous inhabitants of Asterion

## Optional Mac runtime

Run `npm start` inside `agents` for an agent-enabled atrium. See [setup and tests](../techContext.md#mac-agent-experiments) and [model benchmarks](model-benchmarks.md). The normal launchers and Android use the hybrid standalone runtime below. This Mac experiment adds two personal histories and one foreground conversation. F6 starts a bounded social encounter when the residents are idle.

### T26f field encounter

In the Mac host press F6 once, then watch from beside the arrivals path. F6 again cancels. The exercise can spend three OpenRouter requests. From agents run `ENCOUNTER=1 npm test` for scripted replies or `ENCOUNTER=1 npm run live` for a paid headless run.

- In `game/resident_encounter.gd` the skitter approaches stationary Anya. She measures net movement while she can see it within 10 m. As she leaves, the skitter resumes its usual visitor and planter behaviour. Pip and Anya approach each other within a clear 16 m sightline. They stop if the path is blocked and eventually time out. This uses the open plaza and has no search beyond sight or general pathfinding.
- They must remain within 2.5 m and visible to each other to speak. Godot directs a report, a question and a proposed follow-up. The model writes all three lines. Only Anya gets the measurement directly. Pip stores her words as heard. Social prompts exclude personal visitor transcripts. A nearby visitor within 10 m gets captions and local voice playback. Gravity changes, disconnection and cancellation end the exercise. No extra calls after the third line.
- On 28 December both scripted and live headless runs passed. In live run d3d25ace Anya confused displacement with final separation. Clarified the measurement and strengthened the test. In 40804aff she reported 5.34 m of movement toward her. Both runs together used six calls, 1,645 input and 1,024 output tokens, USD 0.00029056. The scripted test also exercises early cancellation. Visual and audible playback remain untested.

### Self-initiated fieldwork

Mac play sets `ASTERION_LIFE=1`. Unlike the F6 encounter, `game/fieldwork.gd` can start when the bridge is free and residents are available. The controller allows three attempts and up to two completed trials. Godot supplies the investigation structure. The agents choose within it.

1. Anya seeks the juvenile and invites Pip. Pip's `probe` selects slow or brisk motion and predicts closer, farther or unchanged relative to Anya.
2. Godot measures two seconds with Pip still and two with Pip moving. The juvenile reacts independently through [local drives](inhabitants.md#how-the-juvenile-reads-movement).
3. Anya receives the measured windows. For each, `displacement_m` measures separation between the juvenile's two positions. Signed `range_change_m = end_m - start_m` measures change in distance from Anya. A sideways move can yield substantial displacement with little range change. Negative means closer.
4. Pip's `follow_up` can end the study or repeat with motion first at the same speed. Godot validates the choice and supplies fallback speech when omitted. Reversing order tests for an order effect. Familiarity, alarm and initial position may still differ.

Scripted checks covered interruption, recovery, feeding, F7 and reversal. Earlier live attempts exposed confusion between displacement and range and missing speech. Godot now supplies the signed measure and formats the observation. The revised live run `7caf78ad` stopped after six requests before a complete reversal was verified. These trials investigate movement. A controlled comparison across gravity settings remains open.

Across the 28 December local experiment log, 138 start/end entries represent 69 requests in 12 runs, including interrupted experiments. Reported usage totalled 53,351 tokens and US$0.0063433. Median request time was 2,094 ms and the maximum was 4,626 ms. These are pooled request measurements across scenarios, independent of whether a behavioural objective succeeded.

### Boundary between thought and action

1. `agents/server.ts` binds a random loopback port and starts Godot with a random WebSocket path. Browser origins are refused. WebSockets let the game send interruptions and outcomes between requests without blocking the physics loop or making the game accept incoming connections. The cost is polling the socket during physics, handling dropped connections and managing the child process. A local HTTP endpoint would suffice for isolated questions. This connection is for the same Mac only.
2. `game/agent_bridge.gd` sends a numbered turn with the speaker, current gravity mode, personal plan, simulation seconds and either visitor text or a measurement. Each actor has a separate controller on the host. The next turn for that actor can abort the previous inference. Each reply proposes one action or dialogue. Game checks cover outstanding ID, current speaker, reach, visibility, gravity, capability and argument shape. IDs are consumed before execution and scoped to a connection. On a failed request the player can ask again. A restart needs a fresh connection and clears physical plans.
3. `agents/runtime.ts` defaults to `~deepseek/deepseek-flash-latest` with `ASTERION_REASONING=none`, `max_tokens=1024`, HTTP 400 compatibility fallback for `reasoning`/`temperature`, and one bounded retry on recoverable errors (`length`, empty, bad tool/JSON, markup). When `ASTERION_JEV=1`, `jevDecide()` calls `~typesafe/jev-latest` (`POST /api/v1/decisions`) first to triage `needs_action`, dynamic neighborhood `target`, `gravity`, `remember`, `unsupported_action`, and `reply_complexity` — short-circuiting direct actions, routing simple banter to `google/gemma-4-26b-a4b-it` (tools disabled), and forcing unsupported physical requests (e.g. "Move in circles", "Do a backflip") to `~deepseek/deepseek-flash-latest` without tools or durable memory writes. `agents/server.ts` tracks per-actor monotonic turn IDs with a `hello` handshake. Each turn places an authoritative `CURRENT LIVE STATE` block (gravity, physical mode/height/speed, task, visitor state, capability boundaries, and a rule not to echo raw status lines) after personal history (up to 12 durable + 16 recent records). Only Godot writes memories through the bridge.
4. Pip can pause a moving escort for Ask or Speak within reach. The waypoint remains intact. A conditional revision replaces the previous intention. Its physical trigger costs no inference. A question alone leaves an interrupted escort paused until instructed to resume or dismissed. Anya can begin a two-condition study. Her eye ray must remain unobstructed within 10 m for a continuous second at one setting. She measures net displacement, asks for help and receives the second sample after a gravity change. Leaving ends the study. The model selects the study and interprets its results. The sampling protocol is authored. Anya cannot move the visitor or set gravity.

### What we reused

Inspected sibling Super Chat at `9a8b6c4`. No changes to that repository. This prototype imports source directly, so changes there can affect the host.

| Component | Decision |
| --- | --- |
| AgentLoop and ToolExecutor | Imported and exercised both with real and scripted responses. One step per event, with per-turn handlers that only collect proposals. Tool success in the loop means a proposal was formed. Only Godot can report motion or arrival. The loop adds read_tool_result and supports PDF tools. The adapter constructs its own small allowlist and rejects unknown or multiple calls before yielding them. |
| ChatEngine and context management | ChatEngine builds its own executor and loop, persists chat sessions and can invoke compactSession. The host needs neither UI state nor hidden summarisation calls. The fixed event window bounds prompt length by count. Revisit token budgeting and preserving important old facts before long sessions. |
| AgentInbox, Topology and ManyBodyOrchestrator | InboxRouter can deliver addressed messages through canReceiveFrom. Use only after Godot has checked a real communication path. Static graphs and debate rounds could share observations across walls or wake every actor for one visitor. The field encounter uses direct delivery after a Godot range check. |
| ThreeTierMemoryStore | Core, staged and archived entries are useful for later consolidation. Its scoring uses Date.now(). Pause, reload and simulation speed need a game clock before adopting it. |
| VercelLLMAdapter and providers | The adapter already supports OpenRouter with AI SDK streaming, budgets and provider profiles. A narrow nonstreaming LLMAdapter here makes billing, the tool list, cancellation and the one-request limit explicit. It only implements the tool path for use by this loop. Extract a package once a second deployment actually needs it. |

### Experiments on 28 December 2026

Mac, Godot 4.8 headless, real time. The selected alias `~deepseek/deepseek-flash-latest` resolved to `deepseek/deepseek-v4.1-flash-1214`. The scripted provider exercises the connection and physics. Only the live runs test language understanding.

- Pip gave directions, interpreted “Take me there”, moved, accepted a lunar-only revision, recalled Cedar, stayed put through Mars, resumed on the Moon and cancelled. A second process reading the same save recalled Cedar without replaying the escort. Anya reported no knowledge of that nickname. Synthetic replies tested a wrong capability, an interrupted request, a duplicate ID and stale gravity.
- Sampling failed with the visitor between Anya and the skitter, consistent with sightline obstruction. With the visitor to the side, both stationary samples were zero. In the controlled moving trial the harness reset the skitter and placed a quiet visitor in range at each onset. Both settings yielded 0.6573 m in 1.011 s, consistent with the current 0.65 m/s scripted approach. Gravity does not directly enter that routine. A first moving trial passed the motion assertions despite a spurious text tool tag. Separate interpretation instructions, markup rejection and numeric comparison checks caught this failure mode. The final reply noted the single trial per setting. Vary visitor speed, sightline and initial conditions before drawing biological conclusions.
- Final run `28219187` had nine requests, 5,140 input and 922 output tokens, USD 0.00050818, median 1.400 s and maximum 2.195 s. During inference 1,916 process frames had a 95th percentile interval of 11.164 ms and maximum of 22.135 ms. These are headless loop intervals, excluding device rendering and speech. Restart `9613d459` used one more call. All development runs together had 35 completed calls, 22,717 input and 3,470 output tokens, USD 0.00244815, median 1.237 s and 95th percentile 2.195 s. HTTP success counts include the malformed interpretation.
- TypeScript checks, scripted bridge, Pip validation, all three standalone scenarios, residents, touch, offline chat and synthetic voice passed. No APK build, microphone or visual acceptance in this experiment.

## Standalone game (`0.7.9`–`0.7.11`)

Both Android and Mac standalone run the same two-stage hybrid through `game/jev_agent.gd` and `game/station_chat.gd` (with offline authored fallback when cloud AI is off or unavailable). When `jev_enabled` is on under OpenRouter, Jev (`~typesafe/jev-latest`) evaluates each typed or spoken turn first:

- **Direct actions** execute immediately without a second LLM call: `assign_pip` (including `target` and `cancel`) for Pip; `observe`, `lead_to` (with optional `when_gravity`), and `cancel_guide` for Anya.
- **Simple non-tool banter** routes to `google/gemma-4-26b-a4b-it` (`reasoning: none`).
- **Complex replies, science, or `unsupported_action` requests** route to `~deepseek/deepseek-flash-latest` (`reasoning: none`, HTTP 400 fallback). Anya can also run a standalone two-gravity skitter study reporting both samples numerically.
- **Grounding:** `game/station_directory.gd` supplies `describe_live_state()` and `describe_neighborhood()` in the **final user message after memory** for both Pip and Anya, so replies reflect actual live gravity (`Earth`/`Mars`/`Moon`/`Zero G`), physical state (`grounded`/`floating`/`falling`/`recovering`), and capability limits.
- **Memory & ambient probes:** Isolated per-actor memory persists in `user://resident-memory-v1.json` (12 durable + 8 recent per actor, wipeable via `Clear memories`). Ambient Jev salience probes (`probe_ambient()`) can trigger brief Gemma comments on feeding, dry Window Garden status, or gravity changes (capped per session with cooldowns).

| Actor / Tool | Parameters | Effect |
| --- | --- | --- |
| Pip `assign_pip` | `task`: `guide_now`, `guide_when`, `announce_change`, `cancel`; optional `target`, `gravity` | Escort to any neighborhood target via Dijkstra route, wait for gravity, announce next change, or cancel |
| Anya `observe` | `{}` | Begin standalone two-condition skitter movement study |
| Anya `lead_to` | `target`; optional `when_gravity` | Walk visitor to any neighborhood target (immediately or on gravity match) |
| Anya `cancel_guide` | `{}` | Cancel Anya's active escort or pending guide task |

Leaving clears a pending task. A reply arriving under a different gravity mode prompts a fresh request. `agents/test_grounding.mjs` verified 7/7 live OpenRouter grounding and routing checks (including honest refusals on "Move in circles." and "Do a backflip!", Earth/Mars/Zero-G state queries, and dynamic Pip→Anya / Anya→Dew routing). See [voice](voice-conversations.md) and [test instructions](../techContext.md).

## Open design questions

How should a saved world reconcile pending work and duplicate action IDs after a restart? Which memories deserve retrieval after 16 events? How should earlier beliefs survive contradictory evidence? When can Anya contact Pip, and what can an absent character learn from the exchange?

## Design references

| Source | What to borrow |
| --- | --- |
| [Stanford Generative Agents](https://arxiv.org/abs/2304.03442) | Retrieve episodes, reflect on evidence and revise plans |
| [Concordia](https://github.com/google-deepmind/concordia/blob/main/concordia/environment/README.md) | Separate individual observations, proposed actions and shared outcomes |
| [Letta](https://docs.letta.com/configuration/memory) | Consolidate identity and memories between conversations |
| [OpenAI Agents SDK](https://openai.github.io/openai-agents-js/guides/human-in-the-loop/) and [LangGraph](https://docs.langchain.com/oss/javascript/langgraph/interrupts) | Resume suspended work and avoid repeated side effects |
| [OpenAgentic](https://github.com/lemonhall/openagentic-sdk-gdscript) | Scope memory to a save and supply a game clock |
| [LimboAI](https://github.com/limbonaut/limboai) | Consider local behaviour trees for longer physical skills |

These are design references. No external agent framework has been integrated.

## Broader acceptance experiments

Ask where the gallery is, say “Take me there”, then interrupt with “Wait until lunar gravity”. Check that Pip resolves the reference, pauses and resumes once. Repeat after a save and after cancellation. Test two actors reaching for the same object. Have Anya relay a finding to Pip and check what an absent character knows. Measure model calls, cost, response time and frame pacing separately from microphone and playback latency.
