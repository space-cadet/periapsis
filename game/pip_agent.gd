extends RefCounted

# The model chooses one intention. Only the simulation can satisfy it.
const TOOL := {"type":"function","function":{
 "name":"assign_pip",
 "description":"Only for a direct request to act. Guide to the gallery now, announce the next gravity change, or wait for a specific gravity before guiding.",
 "parameters":{"type":"object","properties":{
  "task":{"type":"string","enum":["guide_now","announce_change","guide_when"]},
  "gravity":{"type":"string","enum":["earth","mars","moon","zero"],"description":"Required only for guide_when."}},
  "required":["task"],"additionalProperties":false}}}
const MODES := ["earth","mars","moon","zero"]
var task := ""
var target := -1
var initial := -1

static func prompt(index: int) -> String:
 return "You are Pip, a curious tracked guide who can hover over stairs in the arrivals atrium. The observation gallery is up the broad stairs on the right from the dock. Current gravity mode: %s. Answer naturally in at most two short sentences. For explicit supported action requests call assign_pip once. For questions, hypothetical situations, unclear or unsupported requests, reply in words only. Never promise an action in text." % MODES[index]

func accept(calls, index: int) -> bool:
 if not calls is Array or calls.size()!=1 or not calls[0] is Dictionary:
  return false
 var fn = calls[0].get("function")
 if not fn is Dictionary or fn.get("name")!="assign_pip" or not fn.get("arguments") is String:
  return false
 var args = JSON.parse_string(fn.arguments)
 if not args is Dictionary or not args.get("task") in ["guide_now","announce_change","guide_when"]:
  return false
 var mode := MODES.find(args.get("gravity"))
 if args.task=="guide_when":
  if mode<0 or args.size()!=2:
   return false
 elif args.size()!=1:
  return false
 initial = index
 target = mode
 task = args.task
 return true

func poll(index: int) -> String:
 if task.is_empty() or (task=="announce_change" and index==initial) or (task=="guide_when" and index!=target):
  return ""
 var result := task
 task = ""
 return result
