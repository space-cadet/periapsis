extends "res://tests/lab_test.gd"

const Jev = preload("res://jev_agent.gd")
const PipAgent = preload("res://pip_agent.gd")
const PRIMARY := "~deepseek/deepseek-flash-latest"
const FAST := "google/gemma-4-26b-a4b-it"

func run():
 var jev := Jev.new()
 jev.memory_path = "user://jev-test-memory.json"
 jev.clear_memory()

 # Payload builders
 var pip_payload := jev.build_turn_payload("pip", "earth", "idle", "Take me there.")
 check(pip_payload.get("model") == Jev.JEV_MODEL, "Jev model set")
 var pip_q: Dictionary = pip_payload.get("questions", {})
 check(pip_q.has("needs_action") and pip_q.has("task") and pip_q.has("gravity") and pip_q.has("remember") and pip_q.has("unsupported_action") and pip_q.has("reply_complexity"), "Pip Jev questions")
 var anya_payload := jev.build_turn_payload("anya", "earth", "idle", "Observe the skitter.")
 var anya_q: Dictionary = anya_payload.get("questions", {})
 check(anya_q.has("needs_action") and anya_q.has("action") and anya_q.has("target") and anya_q.has("remember") and anya_q.has("unsupported_action") and anya_q.has("reply_complexity"), "Anya Jev questions")

 # Pip: directions / hypothetical -> no tool, route simple to Gemma
 var p_dir := jev.parse_turn("pip", "idle", {"answers": {
  "needs_action": {"noul": 0.02},
  "task": {"choice": "reply_only", "confidence": 0.98},
  "gravity": {"choice": "none", "confidence": 0.95},
  "remember": {"noul": 0.78},
  "reply_complexity": {"choice": "simple", "confidence": 0.90}
 }}, PRIMARY, FAST)
 check(p_dir.ok and p_dir.tool == "" and p_dir.remember and p_dir.model == FAST, "Directions route to Gemma + durable remember")

 # Pip: complex question -> route to DeepSeek
 var p_cmp := jev.parse_turn("pip", "idle", {"answers": {
  "needs_action": {"noul": 0.01},
  "task": {"choice": "reply_only", "confidence": 0.99},
  "gravity": {"choice": "zero", "confidence": 0.85},
  "remember": {"noul": 0.05},
  "reply_complexity": {"choice": "complex", "confidence": 0.88}
 }}, PRIMARY, FAST)
 check(p_cmp.ok and p_cmp.tool == "" and not p_cmp.remember and p_cmp.model == PRIMARY, "Hypothetical routes to DeepSeek")

 # Pip: guide_now, guide_when (moon), announce_change, cancel
 var p_now := jev.parse_turn("pip", "idle", {"answers": {
  "needs_action": {"noul": 0.99},
  "task": {"choice": "guide_now", "confidence": 0.99},
  "gravity": {"choice": "none", "confidence": 0.99},
  "remember": {"noul": 0.02},
  "reply_complexity": {"choice": "simple", "confidence": 0.90}
 }}, PRIMARY, FAST)
 check(p_now.tool == "assign_pip" and p_now.args == {"task": "guide_now"}, "Pip guide_now")

 var p_moon := jev.parse_turn("pip", "escorting", {"answers": {
  "needs_action": {"noul": 0.98},
  "task": {"choice": "guide_when", "confidence": 0.99},
  "gravity": {"choice": "moon", "confidence": 0.97},
  "remember": {"noul": 0.01},
  "reply_complexity": {"choice": "simple", "confidence": 0.90}
 }}, PRIMARY, FAST)
 check(p_moon.tool == "assign_pip" and p_moon.args == {"task": "guide_when", "gravity": "moon"}, "Pip guide_when moon")

 var p_bad_when := jev.parse_turn("pip", "idle", {"answers": {
  "needs_action": {"noul": 0.95},
  "task": {"choice": "guide_when", "confidence": 0.90},
  "gravity": {"choice": "none", "confidence": 0.90},
  "remember": {"noul": 0.0},
  "reply_complexity": {"choice": "simple", "confidence": 0.50}
 }}, PRIMARY, FAST)
 check(p_bad_when.tool == "" and p_bad_when.model == PRIMARY, "Reject guide_when without gravity and low-conf route falls back to DeepSeek")

 var p_ann := jev.parse_turn("pip", "idle", {"answers": {
  "needs_action": {"noul": 0.99},
  "task": {"choice": "announce_change", "confidence": 1.0},
  "gravity": {"choice": "none", "confidence": 1.0},
  "remember": {"noul": 0.0},
  "reply_complexity": {"choice": "simple", "confidence": 0.9}
 }}, PRIMARY, FAST)
 check(p_ann.tool == "assign_pip" and p_ann.args == {"task": "announce_change"}, "Pip announce_change")

 var p_cancel := jev.parse_turn("pip", "escorting", {"answers": {
  "needs_action": {"noul": 0.99},
  "task": {"choice": "cancel", "confidence": 1.0},
  "gravity": {"choice": "none", "confidence": 1.0},
  "remember": {"noul": 0.0},
  "reply_complexity": {"choice": "simple", "confidence": 0.9}
 }}, PRIMARY, FAST)
 check(p_cancel.tool == "assign_pip" and p_cancel.args == {"task": "cancel"}, "Pip cancel")

 # PipAgent cancel validation
 var pip := PipAgent.new()
 check(pip.accept([{"function": {"name": "assign_pip", "arguments": '{"task":"cancel"}'}}], 0) and pip.task == "cancel", "PipAgent accepts cancel")

 # Anya observe vs suppressed when already studying
 var a_obs := jev.parse_turn("anya", "idle", {"answers": {
  "wants_study": {"noul": 0.96},
  "remember": {"noul": 0.10},
  "reply_complexity": {"choice": "simple", "confidence": 0.80}
 }}, PRIMARY, FAST)
 check(a_obs.tool == "observe", "Anya observe when idle")
 var a_busy := jev.parse_turn("anya", "studying skitter", {"answers": {
  "wants_study": {"noul": 0.96},
  "remember": {"noul": 0.10},
  "reply_complexity": {"choice": "complex", "confidence": 0.80}
 }}, PRIMARY, FAST)
 check(a_busy.tool == "", "Anya suppresses observe while studying")

 # Persistent memory isolation & wipe
 jev.remember_durable("pip", "Call me Cedar")
 jev.remember_recent("pip", "visitor", "Where is the gallery?")
 var jev2 := Jev.new()
 jev2.memory_path = "user://jev-test-memory.json"
 jev2.load_memory()
 check("Cedar" in jev2.memory_summary("pip"), "Pip durable recall after reload")
 check("Cedar" not in jev2.memory_summary("anya"), "Anya isolated from Pip memory")
 jev2.clear_memory()
 jev2.load_memory()
 check(jev2.memory_summary("pip").is_empty(), "Clear memory wipes cleanly")

 # Unsupported physical action -> force primary model, no tool, no durable remember
 var p_unsup := jev.parse_turn("pip", "idle", {"answers": {
  "needs_action": {"noul": 0.85},
  "task": {"choice": "guide_now", "confidence": 0.80},
  "gravity": {"choice": "none", "confidence": 0.90},
  "remember": {"noul": 0.82},
  "unsupported_action": {"noul": 0.92},
  "reply_complexity": {"choice": "simple", "confidence": 0.99}
 }}, PRIMARY, FAST)
 check(p_unsup.ok and p_unsup.unsupported and p_unsup.tool == "" and not p_unsup.remember and p_unsup.model == PRIMARY, "Unsupported action blocks tool, memory, and Gemma banter")
 var a_unsup := jev.parse_turn("anya", "idle", {"answers": {
  "needs_action": {"noul": 0.10},
  "action": {"choice": "reply_only", "confidence": 0.90},
  "gravity": {"choice": "none", "confidence": 0.90},
  "remember": {"noul": 0.70},
  "unsupported_action": {"noul": 0.78},
  "reply_complexity": {"choice": "simple", "confidence": 0.95}
 }}, PRIMARY, FAST)
 check(a_unsup.ok and a_unsup.unsupported and a_unsup.tool == "" and not a_unsup.remember and a_unsup.model == PRIMARY, "Anya unsupported action routes to primary model")

 # Ambient parser
 var amb_yes := jev.parse_ambient({"answers": {"should_react": {"noul": 0.91}, "topic": {"choice": "window_garden", "confidence": 0.99}}})
 check(amb_yes.ok and amb_yes.should_react and amb_yes.topic == "window_garden", "Ambient react true")
 var amb_no := jev.parse_ambient({"answers": {"should_react": {"noul": 0.12}, "topic": {"choice": "routine_ignore", "confidence": 0.95}}})
 check(amb_no.ok and not amb_no.should_react, "Ambient ignore false")

 print("JEV failures ", failures)
 quit(int(failures > 0))
