extends RefCounted

# TypeSafe Jev (System One decision layer) + per-actor durable memory.
# Runs natively on Android and Mac standalone via OpenRouter /api/v1/decisions.
const DECISIONS_URL := "https://openrouter.ai/api/v1/decisions"
const JEV_MODEL := "~typesafe/jev-latest"
const FAST_MODEL := "google/gemma-4-26b-a4b-it"
const MODES := ["earth","mars","moon","zero"]
const MAX_DURABLE := 12
const MAX_RECENT := 8

var memory_path := "user://resident-memory-v1.json"
var memory: Dictionary = {
 "pip": {"durable": [], "recent": []},
 "anya": {"durable": [], "recent": []}
}

func _blank_memory() -> Dictionary:
 return {
  "pip": {"durable": [], "recent": []},
  "anya": {"durable": [], "recent": []}
 }

func load_memory():
 memory = _blank_memory()
 if not FileAccess.file_exists(memory_path):
  return
 var file := FileAccess.open(memory_path, FileAccess.READ)
 if not file:
  return
 var raw := file.get_as_text()
 file.close()
 var parser := JSON.new()
 if parser.parse(raw) != OK or not parser.data is Dictionary:
  return
 var parsed: Dictionary = parser.data
 for actor in ["pip", "anya"]:
  var bucket = parsed.get(actor)
  if bucket is Dictionary:
   var dur_src = bucket.get("durable", [])
   var rec_src = bucket.get("recent", [])
   if dur_src is Array:
    memory[actor]["durable"] = dur_src.duplicate().slice(maxi(0, dur_src.size() - MAX_DURABLE))
   if rec_src is Array:
    memory[actor]["recent"] = rec_src.duplicate().slice(maxi(0, rec_src.size() - MAX_RECENT))

func save_memory() -> bool:
 var tmp_path := memory_path + ".tmp"
 var file := FileAccess.open(tmp_path, FileAccess.WRITE)
 if not file:
  return false
 file.store_string(JSON.stringify(memory))
 file.flush()
 var err := file.get_error()
 file.close()
 if err != OK:
  return false
 return DirAccess.rename_absolute(
  ProjectSettings.globalize_path(tmp_path),
  ProjectSettings.globalize_path(memory_path)
 ) == OK

func clear_memory():
 memory = _blank_memory()
 var abs_path := ProjectSettings.globalize_path(memory_path)
 if FileAccess.file_exists(memory_path):
  DirAccess.remove_absolute(abs_path)

func for_actor(actor: String) -> Dictionary:
 if not memory.has(actor):
  return {"durable": [], "recent": []}
 return {
  "durable": memory[actor]["durable"].duplicate(),
  "recent": memory[actor]["recent"].duplicate()
 }

func remember_durable(actor: String, text: String):
 if not memory.has(actor):
  return
 var clean := text.strip_edges().left(240)
 if clean.is_empty():
  return
 var list: Array = memory[actor]["durable"]
 if clean in list:
  return
 list.append(clean)
 while list.size() > MAX_DURABLE:
  list.pop_front()
 save_memory()

func remember_recent(actor: String, who: String, text: String):
 if not memory.has(actor):
  return
 var clean := text.strip_edges().left(240)
 if clean.is_empty():
  return
 var list: Array = memory[actor]["recent"]
 list.append({"who": who, "text": clean})
 while list.size() > MAX_RECENT:
  list.pop_front()
 save_memory()

func memory_summary(actor: String) -> String:
 var bucket: Dictionary = for_actor(actor)
 var lines: Array[String] = []
 var dur: Array = bucket.get("durable", [])
 var rec: Array = bucket.get("recent", [])
 if not dur.is_empty():
  lines.append("Remembered facts:")
  for item in dur:
   lines.append("- " + str(item))
 if not rec.is_empty():
  lines.append("Recent conversation:")
  for entry in rec:
   if entry is Dictionary:
    lines.append("- %s: %s" % [str(entry.get("who", "")), str(entry.get("text", ""))])
 return "\n".join(lines)

func build_turn_payload(actor: String, gravity: String, plan: String, text: String, neighborhood: Array = [], context: String = "") -> Dictionary:
 var bucket: Dictionary = for_actor(actor)
 var target_criteria := {"none": "No specific destination named"}
 if neighborhood.is_empty():
  target_criteria["gallery"] = "Observation Gallery (upper deck overlooking planet and moon)"
 else:
  for item in neighborhood:
   if item is Dictionary and item.has("id"):
    target_criteria[str(item["id"])] = "%s (%s)" % [str(item.get("name",item["id"])),str(item.get("role",""))]
 var questions := {}
 if actor == "pip":
  questions = {
   "needs_action": {
    "type": "noul",
    "instructions": "Is the visitor explicitly instructing Pip to execute, revise, or cancel an action (guide to a destination, wait for gravity, announce gravity change, or cancel), rather than asking a question, hypothetical, or directions?"
   },
   "task": {
    "type": "choice",
    "instructions": "Which Pip action best matches the visitor utterance?",
    "criteria": {
     "reply_only": "Directions, information, small talk, or hypothetical",
     "guide_now": "Explicit request to lead/escort to a person, creature, or place now",
     "guide_when": "Request to lead/escort only when a named gravity is set",
     "announce_change": "Request to call out the next gravity change",
     "cancel": "Request to stop/cancel the current escort or plan"
    }
   },
   "target": {
    "type": "choice",
    "instructions": "Which destination in Pip's neighborhood does the visitor want to be guided to?",
    "criteria": target_criteria
   },
   "gravity": {
    "type": "choice",
    "instructions": "Which gravity mode is referenced (if any)?",
    "criteria": {
     "none": "No specific gravity named",
     "earth": "Earth gravity",
     "mars": "Mars gravity",
     "moon": "Lunar / Moon gravity",
     "zero": "Zero gravity / microgravity"
    }
   },
   "remember": {
    "type": "noul",
    "instructions": "Did the visitor share a durable personal fact worth remembering (such as a name, nickname, or preference)?"
   },
   "unsupported_action": {
    "type": "noul",
    "instructions": "Is the visitor asking this resident to perform a physical trick, arbitrary movement, or station control they cannot do (such as moving in circles, spinning, dancing, doing a flip, jumping on command, or changing station gravity)?"
   },
   "reply_complexity": {
    "type": "choice",
    "instructions": "If Pip responds in words, how complex is the reply?",
    "criteria": {
     "simple": "Short greeting, nickname recall, directions, or simple confirmation",
     "complex": "Scientific reasoning, multi-step explanation, or nuanced comparison"
    }
   }
  }
 else:
  questions = {
   "needs_action": {
    "type": "noul",
    "instructions": "Is the visitor explicitly instructing Anya to execute, revise, or cancel an action (begin observing the skitter, guide the visitor to someone/somewhere, wait for gravity, or cancel), rather than asking a question or small talk?"
   },
   "action": {
    "type": "choice",
    "instructions": "Which Anya action best matches the visitor utterance?",
    "criteria": {
     "reply_only": "Question, information, small talk, or hypothetical",
     "observe": "Begin observing/studying the juvenile skitter's movement",
     "guide_now": "Explicit request to walk/lead the visitor to a person, creature, or place now",
     "guide_when": "Request to lead the visitor only when a named gravity is set",
     "cancel": "Stop/cancel the current escort or waiting task"
    }
   },
   "target": {
    "type": "choice",
    "instructions": "Which destination in Anya's neighborhood does the visitor want to be guided to?",
    "criteria": target_criteria
   },
   "gravity": {
    "type": "choice",
    "instructions": "Which gravity mode is referenced (if any)?",
    "criteria": {
     "none": "No specific gravity named",
     "earth": "Earth gravity",
     "mars": "Mars gravity",
     "moon": "Lunar / Moon gravity",
     "zero": "Zero gravity / microgravity"
    }
   },
   "remember": {
    "type": "noul",
    "instructions": "Did the visitor share a durable personal fact or noteworthy observation worth remembering long-term?"
   },
   "unsupported_action": {
    "type": "noul",
    "instructions": "Is the visitor asking this resident to perform a physical trick, arbitrary movement, or station control they cannot do (such as moving in circles, spinning, dancing, doing a flip, jumping on command, or changing station gravity)?"
   },
   "reply_complexity": {
    "type": "choice",
    "instructions": "If Anya responds in words, how complex is the reply?",
    "criteria": {
     "simple": "Short greeting, unknown nickname reply, or simple fact check",
     "complex": "Scientific analysis, hypothesis discussion, or multi-sample comparison"
    }
   }
  }
 var state := {
  "actor": actor,
  "gravity": gravity,
  "plan": plan,
  "neighborhood": neighborhood,
  "durable": bucket.get("durable", []),
  "recent": bucket.get("recent", []),
  "visitor": text
 }
 if not context.strip_edges().is_empty():
  state["context"] = context
 return {
  "model": JEV_MODEL,
  "state": state,
  "questions": questions
 }

func build_ambient_payload(actor: String, observation: String) -> Dictionary:
 return {
  "model": JEV_MODEL,
  "state": {
   "actor": actor,
   "observation": observation
  },
  "questions": {
   "should_react": {
    "type": "noul",
    "instructions": "Is this observation interesting or salient enough for this station resident to pause briefly and make one short in-character comment?"
   },
   "topic": {
    "type": "choice",
    "instructions": "Which topic best describes the observation?",
    "criteria": {
     "skitter_feeding": "Visitor feeding or interacting with the juvenile skitter",
     "window_garden": "Garden moisture, irrigation, or condensate status",
     "gravity_change": "Station gravity level just switched",
     "routine_ignore": "Routine background activity with no need to comment"
    }
   }
  }
 }

func _read_noul(answers: Dictionary, key: String) -> float:
 var entry = answers.get(key)
 if entry is Dictionary and (entry.get("noul") is float or entry.get("noul") is int):
  return float(entry["noul"])
 return 0.0

func _read_choice(answers: Dictionary, key: String) -> Dictionary:
 var entry = answers.get(key)
 if entry is Dictionary and entry.get("choice") is String:
  var conf := 0.0
  if entry.get("confidence") is float or entry.get("confidence") is int:
   conf = float(entry["confidence"])
  return {"choice": str(entry["choice"]), "confidence": conf}
 return {"choice": "", "confidence": 0.0}

func parse_turn(actor: String, plan: String, data, primary_model: String, fast_model: String, allowed_targets: Array = []) -> Dictionary:
 if not data is Dictionary:
  return {"ok": false}
 var answers = data.get("answers", data.get("results", null))
 if not answers is Dictionary:
  return {"ok": false}
 var rem_prob := _read_noul(answers, "remember")
 var unsupported_prob := _read_noul(answers, "unsupported_action")
 var is_unsupported := unsupported_prob >= 0.55
 var comp := _read_choice(answers, "reply_complexity")
 var comp_choice: String = comp["choice"]
 var comp_conf: float = comp["confidence"]
 var chosen_model := fast_model if (comp_choice == "simple" and comp_conf >= 0.70) else primary_model
 var result := {
  "ok": true,
  "tool": "",
  "args": {},
  "remember": rem_prob >= 0.65,
  "remember_prob": rem_prob,
  "unsupported": is_unsupported,
  "unsupported_prob": unsupported_prob,
  "model": chosen_model,
  "complexity": comp_choice,
  "complexity_conf": comp_conf,
  "action_prob": 0.0
 }
 if is_unsupported:
  result["remember"] = false
  result["model"] = primary_model
  return result
 var tgt_info := _read_choice(answers, "target")
 var tgt: String = tgt_info["choice"]
 var has_valid_tgt: bool = (not tgt.is_empty() and tgt != "none" and (allowed_targets.is_empty() or tgt in allowed_targets))
 var bad_tgt: bool = (not tgt.is_empty() and tgt != "none" and not allowed_targets.is_empty() and not (tgt in allowed_targets))
 var grav_info := _read_choice(answers, "gravity")
 var grav: String = grav_info["choice"]
 if actor == "pip":
  var action_prob := _read_noul(answers, "needs_action")
  result["action_prob"] = action_prob
  var task_info := _read_choice(answers, "task")
  var task: String = task_info["choice"]
  if action_prob >= 0.70:
   if task == "guide_now" and not bad_tgt:
    result["tool"] = "assign_pip"
    var gargs := {"task": "guide_now"}
    if has_valid_tgt:
     gargs["target"] = tgt
    result["args"] = gargs
   elif task == "guide_when" and grav in MODES and not bad_tgt:
    result["tool"] = "assign_pip"
    var wargs := {"task": "guide_when", "gravity": grav}
    if has_valid_tgt:
     wargs["target"] = tgt
    result["args"] = wargs
   elif task in ["announce_change", "cancel"]:
    result["tool"] = "assign_pip"
    result["args"] = {"task": task}
 elif actor == "anya":
  var has_new: bool = answers.has("needs_action")
  var action_prob := _read_noul(answers, "needs_action" if has_new else "wants_study")
  result["action_prob"] = action_prob
  if action_prob >= 0.70:
   if answers.has("action"):
    var act_info := _read_choice(answers, "action")
    var act_choice: String = act_info["choice"]
    if act_choice == "observe" and plan != "studying skitter":
     result["tool"] = "observe"
     result["args"] = {}
    elif act_choice == "guide_now" and has_valid_tgt:
     result["tool"] = "lead_to"
     result["args"] = {"target": tgt}
    elif act_choice == "guide_when" and has_valid_tgt and grav in MODES:
     result["tool"] = "lead_to"
     result["args"] = {"target": tgt, "when_gravity": grav}
    elif act_choice == "cancel":
     result["tool"] = "cancel_guide"
     result["args"] = {}
   elif plan != "studying skitter":
    result["tool"] = "observe"
    result["args"] = {}
 return result

func parse_ambient(data) -> Dictionary:
 if not data is Dictionary:
  return {"ok": false}
 var answers = data.get("answers", data.get("results", null))
 if not answers is Dictionary:
  return {"ok": false}
 var prob := _read_noul(answers, "should_react")
 var topic_info := _read_choice(answers, "topic")
 var topic: String = topic_info["choice"]
 return {
  "ok": true,
  "should_react": prob >= 0.65 and topic != "routine_ignore",
  "prob": prob,
  "topic": topic
 }
