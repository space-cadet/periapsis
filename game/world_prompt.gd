extends CanvasLayer

var game
var caption := Label.new()
var choices := HBoxContainer.new()
var actions: Array = []
var active_title := ""
var active_labels: Array[String] = []

func _ready():
 game = get_parent()
 layer = 4
 add_child(caption)
 add_child(choices)
 caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
 caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 caption.add_theme_constant_override("outline_size",7)
 caption.add_theme_font_size_override("font_size",21)
 caption.hide()
 choices.add_theme_constant_override("separation",10)
 choices.hide()

func resident_busy() -> bool:
 if game.get("breach")!=null:
  return false
 var r = game.get("residents")
 if not r:
  return false
 var crew_only: bool = r.talking < 0 and r.talking_crew < 0 and r.nearby < 0 and r.nearby_crew >= 0
 var has_primary_actions: bool = not r.actions.is_empty() and not crew_only
 return r.talking>=0 or r.talking_crew>=0 or r.nearby>=0 or r.remote>=0 or has_primary_actions or (r.chat and r.chat.visible) or (r.field!=null and r.field.phase!="") or (r.encounter!=null and r.encounter.phase!="")

func hidden_by_ui() -> bool:
 return get_tree().paused or game.terminal.page!="" or game.api_settings.visible or (game.get("vitality") and game.vitality.down(game.pilot)) or (game.has_method("in_shuttle_dock") and game.in_shuttle_dock() and game.shuttle_dock.boarded) or resident_busy()

func set_prompt(title: String, items: Array):
 var labels: Array[String] = []
 for item in items:
  labels.append(str(item.label))
 if title==active_title and labels==active_labels:
  caption.show()
  choices.show()
  return
 active_title = title
 active_labels = labels
 actions = items.duplicate()
 caption.text = title
 caption.show()
 for child in choices.get_children():
  choices.remove_child(child)
  child.queue_free()
 for item in actions:
  var button := Button.new()
  button.text = str(item.label)
  button.custom_minimum_size = Vector2(190,58)
  button.focus_mode = Control.FOCUS_NONE
  button.mouse_filter = Control.MOUSE_FILTER_IGNORE
  choices.add_child(button)
 choices.reset_size()
 choices.show()

func clear_prompt():
 if active_title=="" and actions.is_empty():
  caption.hide()
  choices.hide()
  return
 active_title = ""
 active_labels.clear()
 actions.clear()
 caption.text = ""
 caption.hide()
 for child in choices.get_children():
  choices.remove_child(child)
  child.queue_free()
 choices.hide()

func handle_key(code: int) -> bool:
 if hidden_by_ui() or actions.is_empty():
  return false
 for item in actions:
  if int(item.key)==code:
   item.action.call()
   return true
 return false

func tap(point: Vector2) -> bool:
 if hidden_by_ui() or actions.is_empty():
  return false
 var kids := choices.get_children()
 for i in mini(kids.size(),actions.size()):
  var button := kids[i] as Button
  if button and button.get_global_rect().has_point(point):
   actions[i].action.call()
   return true
 return false

func _physics_process(_dt):
 var center := get_viewport().get_visible_rect().size.x*0.5
 caption.position = Vector2(center-300,125)
 caption.size = Vector2(600,82)
 choices.position = Vector2(center-choices.size.x*0.5,212)
 if hidden_by_ui():
  caption.hide()
  choices.hide()
  return
 var prompt := {}
 var best_d := INF
 for source in [game.get("supplies"), game.get("doors"), game.get("station_systems"), game.get("physics_chamber"), game.get("shuttle_dock")]:
  if source and source.has_method("best_prompt"):
   var cand: Dictionary = source.best_prompt()
   if not cand.is_empty() and float(cand.get("distance", 0.0)) < best_d:
    best_d = float(cand.get("distance", 0.0))
    prompt = cand
 if prompt.is_empty():
  clear_prompt()
 else:
  set_prompt(str(prompt.title),prompt.actions)
