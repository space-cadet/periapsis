extends RefCounted

const URLS := ["https://openrouter.ai/api/v1/models","https://models.dev/api.json?type=all"]

static func rate(value, multiplier: int) -> String:
 if value==null or not str(value).is_valid_float() or float(value)<0:
  return "—"
 return "$"+String.num(float(value)*multiplier,6)

static func parse(provider: int, data) -> Array:
 var rows := []
 if not data is Dictionary:
  return rows
 var source = data.get("data")
 if provider != 0:
  var vendor = data.get("openai")
  if not vendor is Dictionary:
   return rows
  source = vendor.get("models")
 if source is Dictionary:
  source = source.values()
 if not source is Array:
  return rows
 for raw in source:
  if not raw is Dictionary or not raw.get("id") is String or raw.id.is_empty():
   continue
  var modes = raw.get("architecture",{}) if provider==0 else raw.get("modalities",{})
  if not modes is Dictionary:
   continue
  var outputs = modes.get("output_modalities" if provider==0 else "output",["text"])
  var inputs = modes.get("input_modalities" if provider==0 else "input",["text"])
  if not outputs is Array or not inputs is Array or "text" not in outputs or "text" not in inputs:
   continue
  var pricing = raw.get("pricing" if provider==0 else "cost",{})
  if not pricing is Dictionary:
   pricing = {}
  var multiplier := 1000000 if provider==0 else 1
  var input := rate(pricing.get("prompt" if provider==0 else "input"),multiplier)
  var output := rate(pricing.get("completion" if provider==0 else "output"),multiplier)
  rows.append({"id":raw.id,"name":str(raw.get("name",raw.id)),"rates":input+" in   /   "+output+" out"})
 rows.sort_custom(func(a,b): return a.name.naturalnocasecmp_to(b.name)<0)
 return rows
