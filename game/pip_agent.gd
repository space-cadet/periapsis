extends RefCounted

# The model chooses one intention. Only the simulation can satisfy it.
const TOOL := {"type":"function","function":{
 "name":"assign_pip",
 "description":"Only for a direct request to act. Guide to the gallery now, announce the next gravity change, wait for a specific gravity before guiding, or cancel the current escort or waiting task.",
 "parameters":{"type":"object","properties":{
  "task":{"type":"string","enum":["guide_now","announce_change","guide_when","cancel"]},
  "gravity":{"type":"string","enum":["earth","mars","moon","zero"],"description":"Required only for guide_when."}},
  "required":["task"],"additionalProperties":false}}}
const MODES := ["earth","mars","moon","zero"]
var task := ""
var target := -1
var target_id := "gallery"
var initial := -1

static func tool_for(targets: Array[String]) -> Dictionary:
 if targets.is_empty():
  return TOOL
 return {"type":"function","function":{
  "name":"assign_pip",
  "description":"Only for a direct request to act. Guide to a resident, creature, or place in your neighborhood now, announce the next gravity change, wait for a specific gravity before guiding, or cancel the current escort or waiting task.",
  "parameters":{"type":"object","properties":{
   "task":{"type":"string","enum":["guide_now","announce_change","guide_when","cancel"]},
   "target":{"type":"string","enum":targets,"description":"Optional destination ID from your neighborhood (defaults to gallery)."},
   "gravity":{"type":"string","enum":["earth","mars","moon","zero"],"description":"Required only for guide_when."}},
   "required":["task"],"additionalProperties":false}}}

static func prompt(index: int, neighborhood_text: String = "") -> String:
 var base := "You are Pip, a curious tracked guide who can hover over stairs in the arrivals atrium. The observation gallery is up the broad stairs on the right from the dock. Current gravity mode: %s. Answer naturally in 1-2 short sentences of plain English. For explicit supported action requests (guide now to any neighbor/place, guide at a specific gravity, announce next gravity change, or cancel) call assign_pip once with target when a destination is named. For questions, hypothetical situations, unclear or unsupported requests, reply in words only. Never promise an action in text. Report ONLY the live gravity and physical state in CURRENT LIVE STATE. Never pretend or roleplay movements you cannot perform." % MODES[index]
 if not neighborhood_text.is_empty():
  base += "\n\n"+neighborhood_text
 return base

func accept(calls, index: int, allowed_targets: Array = []) -> bool:
 if not calls is Array or calls.size()!=1 or not calls[0] is Dictionary:
  return false
 var fn = calls[0].get("function")
 if not fn is Dictionary or fn.get("name")!="assign_pip" or not fn.get("arguments") is String:
  return false
 var args = JSON.parse_string(fn.arguments)
 if not args is Dictionary or not args.get("task") in ["guide_now","announce_change","guide_when","cancel"]:
  return false
 for k in args.keys():
  if k not in ["task","gravity","target"]:
   return false
 var chosen_target := "gallery"
 if args.has("target"):
  if not args.get("target") is String:
   return false
  chosen_target = str(args.get("target"))
  if not allowed_targets.is_empty() and not (chosen_target in allowed_targets):
   return false
 var mode := MODES.find(args.get("gravity"))
 if args.task=="guide_when":
  if mode<0:
   return false
 elif args.task=="guide_now":
  if args.has("gravity"):
   return false
 elif args.size()!=1:
  return false
 initial = index
 target = mode
 target_id = chosen_target
 task = args.task
 return true

func poll(index: int) -> String:
 if task.is_empty() or (task=="announce_change" and index==initial) or (task=="guide_when" and index!=target):
  return ""
 var result := task
 task = ""
 return result
