# Autonomous inhabitants of Asterion

## What runs today

Pip can accept one assignment from the selected OpenRouter model. Both typed questions and final speech transcripts reach `game/station_chat.gd`. The request includes the current gravity mode and one tool, `assign_pip`. Ordinary text supplies dialogue only. The three exact gallery commands also work locally through [authored interactions](interactions.md).

`game/pip_agent.gd` accepts a single call with a known task and exact argument shape. `game/residents.gd` stops listening while the assignment is pending and checks gravity during physics updates. An assignment is consumed once. No additional model request is needed to wait, start moving or reach the gallery.

| Task | Trigger | Effect |
| --- | --- | --- |
| `guide_now` | Acceptance | Begin the existing escort route |
| `announce_change` | First mode different from the initial mode | Speak the new mode and acceleration |
| `guide_when` | Current mode matches `earth`, `mars`, `moon` or `zero` | Begin the escort, immediately if already matched |

Leaving clears a pending task. A reply arriving under a different gravity mode prompts a fresh request. Once underway, escort movement has its own waiting, dismissal and return rules. Anya still uses single-turn dialogue. Neither character remembers earlier conversations. See [voice](voice-conversations.md) and [test instructions](../techContext.md).

## Proposed two-character experiment

Keep Godot responsible for time, visibility, navigation, collisions, inventories and outcomes. Each inhabitant receives only what they can perceive or have been told. Pip can give outdated directions if Anya has moved since he last saw her. A character's belief may change without rewriting the underlying observations.

Try the existing TypeScript exports in the sibling Super Chat checkout before extracting a separate package. The first candidate is a Mac process connected to Godot over WebSockets. This is a design proposal. The present game runs without that process. Preserve authored offline actions and local speech. Assess standalone Android execution separately.

- Use one session per save and character. Start with Super Chat's AgentLoop, ToolExecutor and provider adapters. Inspect chat-specific PDF and saved-result handling before changing shared code. Give characters only game tools.
- Feed observations into an inbox. Coalesce repeated stimuli and wake a character on conversation, a relevant change, a due goal or an action result. Limit model turns and spending. Keep movement and reflexes local while the model is busy.
- Give each physical action an ID. Godot checks capability, range and current state, then reports acceptance and eventual success, failure or cancellation. Reject stale replies. Across a restart, reconcile pending work and return recorded outcomes for duplicate IDs. Cancelling inference alone cannot stop a moving actor.
- Keep recent exchanges, personal history, goals and relationships separate. Retrieve memories by relevance, importance and recency using simulation time. Super Chat's ThreeTierMemoryStore currently uses wall time. Keep observations, reports and inferred beliefs distinguishable. Link reflections to supporting events, allow revision and let players clear stored memories. Disclose any new history sent to providers.
- Give Anya a research goal and let her request assistance from Pip. Their dialogue should depend on proximity or an explicit communications channel. Derive observations from measured skitter motion. Do not give Anya a predetermined experimental conclusion.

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

## Acceptance experiments

Ask where the gallery is, say “Take me there”, then interrupt with “Wait until lunar gravity”. Check that Pip resolves the reference, pauses and resumes once. Repeat after a save and after cancellation. Test two actors reaching for the same object. Have Anya relay a finding to Pip and check what an absent character knows. Measure model calls, cost, response time and frame pacing separately from microphone and playback latency.
