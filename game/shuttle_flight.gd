extends RigidBody3D

signal dock_requested
signal launch_requested
signal save_requested
signal recover_requested
signal fire_requested
signal course_toggle_requested
signal voice_tutorial_changed(enabled: bool)
signal flight_mode_changed(mode: int)
signal settings_requested(force_state: int)
signal camera_view_changed(view_mode: String)
signal auto_dock_changed(active: bool)

enum FlightMode { DOCKED, FREE }

const SAVE_VERSION := 1
const CONTROLS_PREFS_PATH := "user://flight-controls-v1.cfg"
const MAX_THRUST_ACCEL := 8.0
const BOOST_MULTIPLIER := 2.0
const MAX_ANGULAR_SPEED := 1.8
const BASE_MAX_ANGULAR_SPEED := 1.45
const ANGULAR_ACCEL := 0.95
const ROTATION_DEADZONE := 0.08
const ROTATION_EXPO := 1.65
const BRAKE_ACCEL := 8.0
const MAX_SPEED := 120.0
const TUTORIAL_MAX_SPEED := 18.0
const TUTORIAL_BOOST_MAX_SPEED := 28.0
const TUTORIAL_MAX_SPIN := 1.05
const DOCK_DISTANCE := 18.0
const DOCK_SPEED := 2.2
const DOCK_SPIN := 0.45
const DOCK_ALIGNMENT_RAD := 0.61
const AUTO_DOCK_DISTANCE := 65.0
const AUTO_DOCK_LATERAL := 32.0

var flight_mode := FlightMode.DOCKED
var home_transform := Transform3D.IDENTITY
var hull_health := 100.0
var max_hull_health := 100.0
var ship_thrust_mult := 1.0
var ship_turn_mult := 1.0
var ship_fire_cooldown := 0.22
var launch_enabled := false
var flight_assist := false
var tutorial_limiter := false
var external_settings_handler := false
var auto_dock_active := false
var last_thrust_level := 0.0
var controls_prefs_path := CONTROLS_PREFS_PATH
var control_prefs := {
 "invert_forward": false,
 "invert_strafe": false,
 "invert_vertical": false,
 "invert_pitch": false,
 "invert_yaw": false,
 "invert_roll": false,
 "thrust_scale": 1.0,
 "rotation_scale": 1.0,
 "rotation_damping": 0.5,
 "voice_tutorial": true,
 "propulsion_mode": "cruise",
 "flight_assist": false,
 "hud_view": "tactical",
 "camera_view": "cockpit",
}
var control_layout := {}
var swap_pads := false
var layout_edit_mode := false
var layout_backup := {}
var swap_pads_backup := false
var fire_cooldown := 0.0
var hit_marker_timer := 0.0
var hud_course_state := {}
var touch_enabled := OS.has_feature("mobile") or "--touch" in OS.get_cmdline_user_args()
var touch_layer: CanvasLayer
var touch_root: Control
var hud_reticle: Control
var controls_panel: PanelContainer
var layout_editor: Control
var controls_tab := "handling"
var controls_tab_buttons := {}
var controls_tab_pages := {}
var pref_buttons := {}
var scale_labels := {}
var scale_sliders := {}
var panel_mode_label: Label
var swap_pads_button: Button
var voice_coach_button: Button
var propulsion_mode_button: Button
var propulsion_desc_label: Label
var assist_panel_button: Button
var translation_pad: Control
var rotation_pad: Control
var readout_label: Label
var controls_button: Button
var hud_button: Button
var auto_dock_button: Button
var course_button: Button
var fire_button: Button
var assist_button: Button
var launch_button: Button
var dock_button: Button
var save_button: Button
var control_thrust := Vector3.ZERO
var control_rotation := Vector3.ZERO
var control_brake := false
var control_boost := false
var touch_actions := {}
var touch_translation := Vector2.ZERO
var touch_rotation := Vector2.ZERO

class FlightControlPad extends Control:
 signal axis_changed(value: Vector2)
 var finger := -1
 var value := Vector2.ZERO
 var label_text := ""

 func _ready():
  mouse_filter = Control.MOUSE_FILTER_STOP
  queue_redraw()

 func _draw():
  var center := size*0.5
  var radius := minf(size.x,size.y)*0.44
  draw_circle(center,radius,Color(0.035,0.12,0.17,0.72))
  draw_arc(center,radius,0.0,TAU,48,Color(0.43,0.83,0.91,0.8),3.0,true)
  draw_arc(center,radius*0.52,0.0,TAU,48,Color(0.43,0.83,0.91,0.32),1.5,true)
  draw_circle(center+value*radius*0.62,radius*0.24,Color(0.29,0.72,0.79,0.9))
  if not label_text.is_empty():
   draw_string(ThemeDB.fallback_font, Vector2(0.0, size.y - 18.0), label_text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, Color(0.80, 0.95, 1.0, 0.85))

 func _set_value(point: Vector2):
  var radius := minf(size.x,size.y)*0.44
  value = ((point-size*0.5)/maxf(radius,1.0)).limit_length(1.0)
  axis_changed.emit(value)
  queue_redraw()

 func set_axis(axis: Vector2):
  value = axis.limit_length(1.0)
  axis_changed.emit(value)
  queue_redraw()

 func _gui_input(event):
  if event is InputEventScreenTouch:
   if event.pressed and finger<0:
    finger = event.index
    _set_value(event.position)
    accept_event()
   elif not event.pressed and finger==event.index:
    finger = -1
    _set_value(size*0.5)
    accept_event()
  elif event is InputEventScreenDrag and finger==event.index:
   _set_value(event.position)
   accept_event()
  elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
   if event.pressed and finger<0:
    finger = -2
    _set_value(event.position)
    accept_event()
   elif not event.pressed and finger==-2:
    finger = -1
    _set_value(size*0.5)
    accept_event()
  elif event is InputEventMouseMotion and finger==-2:
   _set_value(event.position)
   accept_event()

class FlightSettingSlider extends Control:
 var min_val := 0.0
 var max_val := 1.0
 var step_val := 0.05
 var value := 0.5
 var accent := Color("5fd9eb")
 var on_change: Callable
 var finger := -1

 func _ready():
  custom_minimum_size = Vector2(210, 36)
  mouse_filter = Control.MOUSE_FILTER_STOP
  queue_redraw()

 func set_range(lo: float, hi: float, step_v: float, col := Color("5fd9eb")):
  min_val = lo
  max_val = hi
  step_val = step_v
  accent = col
  queue_redraw()

 func set_value_silent(v: float):
  value = clampf(v, min_val, max_val)
  queue_redraw()

 func _frac() -> float:
  return clampf((value - min_val) / maxf(max_val - min_val, 0.0001), 0.0, 1.0)

 func _draw():
  var h := size.y
  var w := size.x
  var pad_x := 10.0
  var track_w := maxf(w - pad_x * 2.0, 10.0)
  var track_h := 8.0
  var track_y := (h - track_h) * 0.5
  var frac := _frac()
  var bg := StyleBoxFlat.new()
  bg.bg_color = Color(0.06, 0.16, 0.22, 0.95)
  bg.border_color = Color(0.24, 0.44, 0.52, 0.9)
  bg.set_border_width_all(1)
  bg.set_corner_radius_all(4)
  draw_style_box(bg, Rect2(pad_x, track_y, track_w, track_h))
  if frac > 0.005:
   var fill := StyleBoxFlat.new()
   fill.bg_color = accent
   fill.set_corner_radius_all(4)
   draw_style_box(fill, Rect2(pad_x, track_y, maxf(track_w * frac, 6.0), track_h))
  var thumb_x := pad_x + track_w * frac
  var thumb_c := Vector2(thumb_x, h * 0.5)
  draw_circle(thumb_c, 10.5, Color(0.03, 0.09, 0.14, 0.95))
  draw_circle(thumb_c, 9.0, accent)
  draw_circle(thumb_c, 3.6, Color("eefaff"))

 func _apply_x(px: float, commit: bool):
  var pad_x := 10.0
  var frac := clampf((px - pad_x) / maxf(size.x - pad_x * 2.0, 1.0), 0.0, 1.0)
  value = clampf(snappedf(min_val + frac * (max_val - min_val), step_val), min_val, max_val)
  queue_redraw()
  if on_change.is_valid():
   on_change.call(value, commit)

 func _gui_input(event):
  if event is InputEventScreenTouch:
   if event.pressed and finger < 0:
    finger = event.index
    _apply_x(event.position.x, false)
    accept_event()
   elif not event.pressed and finger == event.index:
    finger = -1
    _apply_x(event.position.x, true)
    accept_event()
  elif event is InputEventScreenDrag and finger == event.index:
   _apply_x(event.position.x, false)
   accept_event()
  elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
   if event.pressed and finger < 0:
    finger = -2
    _apply_x(event.position.x, false)
    accept_event()
   elif not event.pressed and finger == -2:
    finger = -1
    _apply_x(event.position.x, true)
    accept_event()
  elif event is InputEventMouseMotion and finger == -2:
   _apply_x(event.position.x, false)
   accept_event()

class FlightReticle extends Control:
 var ship
 var font: Font

 func _ready():
  mouse_filter = Control.MOUSE_FILTER_IGNORE
  set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
  font = ThemeDB.fallback_font

 func _draw():
  if ship == null or not is_instance_valid(ship):
   return
  var cam := get_viewport().get_camera_3d()
  var view_size := size
  if view_size.x < 10.0 or view_size.y < 10.0:
   return
  var center := view_size * 0.5
  var cyan := Color("6be8ff")
  var green := Color("5ef2a8")
  var amber := Color("f49e38")
  var dock_ready: bool = ship.can_dock(ship.home_transform)

  # Subtle boresight reticle
  var aim_col := Color(cyan.r, cyan.g, cyan.b, 0.72)
  draw_line(center + Vector2(-24, 0), center + Vector2(-8, 0), aim_col, 1.8, true)
  draw_line(center + Vector2(8, 0), center + Vector2(24, 0), aim_col, 1.8, true)
  draw_polyline(PackedVector2Array([center + Vector2(-5, 4), center + Vector2(0, 8), center + Vector2(5, 4)]), aim_col, 1.8, true)
  draw_circle(center, 2.0, aim_col)
  if float(ship.hit_marker_timer) > 0.0:
   var hm_col := Color("ffcb57")
   for sx in [-1.0, 1.0]:
    for sy in [-1.0, 1.0]:
     draw_line(center + Vector2(sx * 7.0, sy * 7.0), center + Vector2(sx * 16.0, sy * 16.0), hm_col, 2.4, true)

  if cam != null and is_instance_valid(cam):
   # Artificial horizon / roll ladder with explicit Bay 01 "UP" marker in FREE flight.
   if ship.flight_mode == 1:
    var rel_basis: Basis = ship.home_transform.basis.orthonormalized().inverse() * ship.global_basis.orthonormalized()
    var fwd_r: Vector3 = -rel_basis.z
    var right_r: Vector3 = rel_basis.x
    var up_r: Vector3 = rel_basis.y
    var pitch_rad := asin(clampf(fwd_r.y, -1.0, 1.0))
    var roll_rad := atan2(right_r.y, up_r.y)
    var roll_deg := rad_to_deg(roll_rad)
    var up_aligned := absf(roll_deg) < 12.0 and up_r.y > 0.5
    var h_col := Color(green.r, green.g, green.b, 0.55) if up_aligned else Color(cyan.r, cyan.g, cyan.b, 0.42)
    var r_axis := Vector2(cos(-roll_rad), sin(-roll_rad))
    var u_axis := Vector2(-sin(-roll_rad), cos(-roll_rad))
    var h_center: Vector2 = center + u_axis * clampf(pitch_rad * 120.0, -90.0, 90.0)
    for side: float in [-1.0, 1.0]:
     var p0: Vector2 = h_center + r_axis * (side * 58.0)
     var p1: Vector2 = h_center + r_axis * (side * 106.0)
     draw_line(p0, p1, h_col, 2.0, true)
     draw_line(p0, p0 + u_axis * 10.0, h_col, 2.0, true)
    # Prominent zenith "▲ BAY UP" indicator pointing toward Bay 01 +Y.
    var caret_base := center + u_axis * -96.0
    var up_col := green if up_aligned else Color("7ef2ff")
    draw_colored_polygon(PackedVector2Array([caret_base, caret_base + r_axis * 6.0 + u_axis * -9.0, caret_base - r_axis * 6.0 + u_axis * -9.0]), up_col)
    if str(ship.control_prefs.get("hud_view", "tactical")) != "minimal":
     var up_lbl_pt := center + u_axis * -118.0 + Vector2(-46.0, 4.0)
     draw_string(font, up_lbl_pt, "▲ BAY UP  %+03.0f°" % roll_deg, HORIZONTAL_ALIGNMENT_CENTER, 92.0, 11, up_col)

   # Prograde / retrograde velocity markers + drift tether line
   var speed: float = ship.linear_velocity.length()
   if ship.flight_mode == 1 and speed > 0.3:
    var vel_dir: Vector3 = ship.linear_velocity / speed
    var pro_world: Vector3 = cam.global_position + vel_dir * 80.0
    if not cam.is_position_behind(pro_world):
     var p := cam.unproject_position(pro_world)
     if Rect2(Vector2(24, 24), view_size - Vector2(48, 48)).has_point(p):
      var pc := Color("a8f5ff")
      var pd := p - center
      if speed > 0.4 and pd.length() > 30.0:
       draw_line(center + pd.normalized() * 24.0, p - pd.normalized() * 10.0, Color(pc.r, pc.g, pc.b, 0.32), 1.3, true)
      draw_arc(p, 9.0, 0.0, TAU, 24, pc, 1.8, true)
      draw_line(p + Vector2(-15, 0), p + Vector2(-9, 0), pc, 1.8, true)
      draw_line(p + Vector2(9, 0), p + Vector2(15, 0), pc, 1.8, true)
      draw_line(p + Vector2(0, -14), p + Vector2(0, -9), pc, 1.8, true)
    var ret_world: Vector3 = cam.global_position - vel_dir * 80.0
    if not cam.is_position_behind(ret_world):
     var r := cam.unproject_position(ret_world)
     if Rect2(Vector2(24, 24), view_size - Vector2(48, 48)).has_point(r):
      var rc := Color(amber.r, amber.g, amber.b, 0.85)
      draw_arc(r, 9.0, 0.0, TAU, 24, rc, 1.8, true)
      draw_line(r + Vector2(-6, -6), r + Vector2(6, 6), rc, 1.6, true)
      draw_line(r + Vector2(-6, 6), r + Vector2(6, -6), rc, 1.6, true)

   # Home Bay 01 target diamond / off-screen chevron
   var home_pos: Vector3 = ship.home_transform.origin
   var home_dist: float = ship.global_position.distance_to(home_pos)
   var home_col := green if dock_ready else (amber if ship.flight_mode == 1 else Color(cyan.r, cyan.g, cyan.b, 0.55))
   if ship.flight_mode == 1 or home_dist > 2.5:
    var behind := cam.is_position_behind(home_pos)
    var sp := cam.unproject_position(home_pos)
    if behind:
     sp = center + (center - sp)
    var margin := 56.0
    var bounds := Rect2(Vector2(margin, margin + 28.0), view_size - Vector2(margin * 2.0, margin * 2.0 + 28.0))
    if behind or not bounds.has_point(sp):
     var dir := (sp - center).normalized()
     if dir.length_squared() < 0.001:
      dir = Vector2.UP
     var half_w := bounds.size.x * 0.5
     var half_h := bounds.size.y * 0.5
     var bc := bounds.get_center()
     var tx := half_w / maxf(absf(dir.x), 0.001)
     var ty := half_h / maxf(absf(dir.y), 0.001)
     var edge := bc + dir * minf(tx, ty)
     var perp := dir.orthogonal()
     draw_colored_polygon(PackedVector2Array([edge + dir * 10.0, edge - dir * 6.0 + perp * 7.0, edge - dir * 6.0 - perp * 7.0]), home_col)
     draw_string(font, edge + Vector2(-34, 22), "BAY 01  %.0fm" % home_dist, HORIZONTAL_ALIGNMENT_CENTER, 80, 12, home_col)
    else:
     var d := 13.0
     draw_polyline(PackedVector2Array([sp + Vector2(0, -d), sp + Vector2(d, 0), sp + Vector2(0, d), sp + Vector2(-d, 0), sp + Vector2(0, -d)]), home_col, 2.0, true)
     if dock_ready:
      draw_arc(sp, 24.0, 0.0, TAU, 32, green, 2.0, true)
     draw_string(font, sp + Vector2(-46, 28), "BAY 01  %.0fm" % home_dist, HORIZONTAL_ALIGNMENT_CENTER, 92, 12, home_col)

   # Tutorial course active gate marker & training range target brackets
   var cs: Dictionary = ship.hud_course_state
   if bool(cs.get("has_gate", false)):
    var gpos: Vector3 = cs.get("gate_pos", Vector3.ZERO)
    var gdist: float = ship.global_position.distance_to(gpos)
    var gidx: int = int(cs.get("gate_index", 0)) + 1
    var gbehind := cam.is_position_behind(gpos)
    var gp := cam.unproject_position(gpos)
    if gbehind:
     gp = center + (center - gp)
    var gmargin := 62.0
    var gbounds := Rect2(Vector2(gmargin, gmargin + 28.0), view_size - Vector2(gmargin * 2.0, gmargin * 2.0 + 28.0))
    var gcol := Color("f4b04c")
    if gbehind or not gbounds.has_point(gp):
     var gdir := (gp - center).normalized()
     if gdir.length_squared() < 0.001:
      gdir = Vector2.UP
     var gtx := (gbounds.size.x * 0.5) / maxf(absf(gdir.x), 0.001)
     var gty := (gbounds.size.y * 0.5) / maxf(absf(gdir.y), 0.001)
     var gedge := gbounds.get_center() + gdir * minf(gtx, gty)
     var gperp := gdir.orthogonal()
     draw_colored_polygon(PackedVector2Array([gedge + gdir * 10.0, gedge - gdir * 6.0 + gperp * 7.0, gedge - gdir * 6.0 - gperp * 7.0]), gcol)
     draw_string(font, gedge + Vector2(-38, -12), "G%d  %.0fm" % [gidx, gdist], HORIZONTAL_ALIGNMENT_CENTER, 76, 12, gcol)
    else:
     var s := 16.0
     draw_rect(Rect2(gp - Vector2(s, s), Vector2(s * 2.0, s * 2.0)), gcol, false, 2.0)
     draw_string(font, gp + Vector2(-42, s + 16), "GATE %d  %.0fm" % [gidx, gdist], HORIZONTAL_ALIGNMENT_CENTER, 84, 12, gcol)

   var tlist: Array = cs.get("target_positions", [])
   for tpos in tlist:
    if not (tpos is Vector3):
     continue
    var tdist: float = ship.global_position.distance_to(tpos)
    if tdist > 220.0 or cam.is_position_behind(tpos):
     continue
    var tp := cam.unproject_position(tpos)
    if not Rect2(Vector2(20, 20), view_size - Vector2(40, 40)).has_point(tp):
     continue
    var near_aim: bool = tp.distance_to(center) < 38.0
    var tc := Color("ffd452") if near_aim else Color("ff7b3a")
    var r := 12.0 if near_aim else 10.0
    draw_polyline(PackedVector2Array([tp + Vector2(-r + 4, -r), tp + Vector2(-r, -r), tp + Vector2(-r, r), tp + Vector2(-r + 4, r)]), tc, 1.8, true)
    draw_polyline(PackedVector2Array([tp + Vector2(r - 4, -r), tp + Vector2(r, -r), tp + Vector2(r, r), tp + Vector2(r - 4, r)]), tc, 1.8, true)

   # Center-ring steering arrow when active target (gate or Bay 01) is > 12 deg off-axis, even behind pilot.
   if ship.flight_mode == 1:
    var has_steer_gate: bool = bool(cs.get("has_gate", false))
    var steer_target: Vector3 = cs.get("gate_pos", Vector3.ZERO) if has_steer_gate else home_pos
    var steer_col: Color = Color("f4b04c") if has_steer_gate else green
    var steer_label: String = "GATE %d  %.0fm" % [int(cs.get("gate_index", 0)) + 1, ship.global_position.distance_to(steer_target)] if has_steer_gate else "BAY 01  %.0fm" % ship.global_position.distance_to(steer_target)
    var target_local: Vector3 = cam.global_transform.affine_inverse() * steer_target
    if target_local.length_squared() > 0.01:
     var ang_off: float = Vector3.FORWARD.angle_to(target_local.normalized())
     if ang_off > deg_to_rad(12.0):
      var steer_radius: float = 92.0
      var s_dir: Vector2 = Vector2(target_local.x, -target_local.y)
      if s_dir.length_squared() < 0.0001:
       s_dir = Vector2.RIGHT
      else:
       s_dir = s_dir.normalized()
      var s_perp: Vector2 = s_dir.orthogonal()
      draw_arc(center, steer_radius, 0.0, TAU, 48, Color(steer_col.r, steer_col.g, steer_col.b, 0.24), 1.4, true)
      var tip: Vector2 = center + s_dir * (steer_radius + 14.0)
      var base_pt: Vector2 = center + s_dir * (steer_radius - 6.0)
      draw_colored_polygon(PackedVector2Array([tip, base_pt + s_perp * 9.0, base_pt - s_perp * 9.0]), steer_col)
      draw_arc(center, steer_radius, s_dir.angle() - 0.35, s_dir.angle() + 0.35, 16, steer_col, 3.0, true)
      var lbl_pt: Vector2 = center + s_dir * (steer_radius + 28.0) + Vector2(-46.0, 4.0)
      draw_string(font, lbl_pt, steer_label, HORIZONTAL_ALIGNMENT_CENTER, 92.0, 12, steer_col)

  # HUD view-specific telemetry layout: tactical (center-ring), classic (larger top-left), minimal (clean boresight).
  var hud_view: String = str(ship.control_prefs.get("hud_view", "tactical"))
  var thrust_frac := clampf(float(ship.last_thrust_level) / 1.5, 0.0, 1.0)
  var speed_val: float = ship.linear_velocity.length()
  var pmode: String = str(ship.control_prefs.get("propulsion_mode", "cruise"))
  var pmode_txt: String = "CRUISE" if pmode == "cruise" else ("COUPLED" if pmode == "coupled" else "NEWTONIAN")
  var pmode_col: Color = green if pmode == "cruise" else (cyan if pmode == "coupled" else amber)
  var damp_pct: int = roundi(float(ship.control_prefs.get("rotation_damping", 0.5)) * 100.0)
  var cs2: Dictionary = ship.hud_course_state
  var auto_on: bool = bool(ship.auto_dock_active)
  var auto_ok: bool = ship.can_auto_dock(ship.home_transform)

  if hud_view == "minimal":
   if auto_on:
    draw_string(font, Vector2(center.x - 110.0, 62.0), "AUTO-DOCK ACTIVE", HORIZONTAL_ALIGNMENT_CENTER, 220.0, 15, green)
   elif auto_ok:
    draw_string(font, Vector2(center.x - 110.0, 62.0), "AUTO-DOCK READY", HORIZONTAL_ALIGNMENT_CENTER, 220.0, 13, Color("7ef2ff"))
   return

  if hud_view == "tactical":
   # Left center-ring telemetry chip: bold Speed, vertical Throttle bar, signed local drift bars.
   var lw := 136.0
   var lh := 142.0
   var lrect := Rect2(center.x - 286.0, center.y - lh * 0.5, lw, lh)
   draw_rect(lrect, Color(0.025, 0.085, 0.13, 0.62))
   draw_rect(lrect, Color(cyan.r, cyan.g, cyan.b, 0.42), false, 1.4)
   draw_string(font, lrect.position + Vector2(10, 20), "SPEED", HORIZONTAL_ALIGNMENT_LEFT, 90, 11, Color("8fd8e3"))
   draw_string(font, lrect.position + Vector2(10, 50), "%.1f" % speed_val, HORIZONTAL_ALIGNMENT_LEFT, 82, 28, Color("eefaff"))
   draw_string(font, lrect.position + Vector2(82, 50), "m/s", HORIZONTAL_ALIGNMENT_LEFT, 36, 12, Color("99ced6"))
   # Vertical throttle gauge along right edge of left chip
   var thr_bar := Rect2(lrect.end.x - 16.0, lrect.position.y + 14.0, 8.0, lh - 28.0)
   draw_rect(thr_bar, Color(0.06, 0.17, 0.24, 0.90))
   if thrust_frac > 0.01:
    var fh := thr_bar.size.y * thrust_frac
    draw_rect(Rect2(thr_bar.position.x, thr_bar.end.y - fh, thr_bar.size.x, fh), amber if float(ship.last_thrust_level) > 1.02 else cyan)
   var lvel: Vector3 = ship.global_basis.orthonormalized().inverse() * ship.linear_velocity
   var axis_rows := [["FWD", -lvel.z], ["LAT", lvel.x], ["VRT", lvel.y]]
   for i in 3:
    var ay: float = lrect.position.y + 72.0 + float(i) * 21.0
    var av: float = float(axis_rows[i][1])
    draw_string(font, Vector2(lrect.position.x + 10.0, ay + 10.0), str(axis_rows[i][0]), HORIZONTAL_ALIGNMENT_LEFT, 34.0, 11, Color("99ced6"))
    var bar_mid := lrect.position.x + 76.0
    draw_rect(Rect2(bar_mid - 30.0, ay + 3.0, 60.0, 6.0), Color(0.07, 0.18, 0.24, 0.90))
    var norm_a := clampf(av / 18.0, -1.0, 1.0)
    if absf(norm_a) > 0.02:
     var aw := norm_a * 28.0
     var acol := green if absf(av) < 2.2 else cyan
     draw_rect(Rect2(bar_mid if aw >= 0.0 else bar_mid + aw, ay + 3.0, absf(aw), 6.0), acol)

   # Right center-ring docking chip: Bay 01 distance, DIST / SPD / ALIGN ticks, AUTO-DOCK status.
   var rw := 136.0
   var rh := 142.0
   var rrect := Rect2(center.x + 150.0, center.y - rh * 0.5, rw, rh)
   var rdist: float = ship.global_position.distance_to(ship.home_transform.origin)
   var align_deg: float = rad_to_deg(ship._dock_alignment_rad(ship.home_transform))
   var dist_ok: bool = rdist <= float(ship.DOCK_DISTANCE)
   var spd_ok: bool = speed_val <= float(ship.DOCK_SPEED)
   var align_ok: bool = ship._dock_alignment_rad(ship.home_transform) <= float(ship.DOCK_ALIGNMENT_RAD)
   draw_rect(rrect, Color(0.025, 0.085, 0.13, 0.62))
   draw_rect(rrect, green if dock_ready else (amber if auto_on else Color(cyan.r, cyan.g, cyan.b, 0.42)), false, 1.6 if dock_ready or auto_on else 1.4)
   draw_string(font, rrect.position + Vector2(10, 20), "BAY 01", HORIZONTAL_ALIGNMENT_LEFT, 90, 11, green if dock_ready else amber)
   draw_string(font, rrect.position + Vector2(10, 48), "%.0f m" % rdist, HORIZONTAL_ALIGNMENT_LEFT, 116, 24, Color("eefaff"))
   var ticks_info := [["DST", dist_ok, "%.0fm" % rdist], ["SPD", spd_ok, "%.1f" % speed_val], ["ALN", align_ok, "%.0f°" % align_deg]]
   for i in 3:
    var ty: float = rrect.position.y + 68.0 + float(i) * 18.0
    var ok_i := bool(ticks_info[i][1])
    var tc := green if ok_i else amber
    draw_circle(Vector2(rrect.position.x + 16.0, ty + 4.0), 4.0, tc)
    draw_string(font, Vector2(rrect.position.x + 26.0, ty + 8.0), "%s  %s" % [ticks_info[i][0], ticks_info[i][2]], HORIZONTAL_ALIGNMENT_LEFT, 98.0, 11, tc)
   var badge_txt := "AUTO ACTIVE" if auto_on else ("DOCK READY" if dock_ready else ("AUTO READY" if auto_ok else "OUT OF CONE"))
   var badge_col := green if (auto_on or dock_ready) else (cyan if auto_ok else Color("86a8b2"))
   draw_string(font, rrect.position + Vector2(6, 130), badge_txt, HORIZONTAL_ALIGNMENT_CENTER, rw - 12.0, 11, badge_col)

   # Subtle top-left compact status pill beneath FlightReadout
   var status_txt := "THR %3.0f%%  ·  %s  ·  DAMP %d%%%s" % [thrust_frac * 100.0, pmode_txt, damp_pct, "  ·  ASSIST" if bool(ship.flight_assist) else ""]
   draw_string(font, Vector2(24.0, 52.0), status_txt, HORIZONTAL_ALIGNMENT_LEFT, 480.0, 13, pmode_col)
   if not cs2.is_empty():
    var g_done: int = int(cs2.get("gate_index", 0))
    var g_tot: int = int(cs2.get("gate_total", 6))
    var r_done: int = int(cs2.get("range_cleared", 0))
    var r_tot: int = int(cs2.get("range_total", 6))
    draw_string(font, Vector2(24.0, 72.0), "COURSE %d/%d  ·  RANGE %d/%d" % [g_done, g_tot, r_done, r_tot], HORIZONTAL_ALIGNMENT_LEFT, 320.0, 13, Color("b8eff5"))
   return

  # Classic view: enlarged top-left telemetry block.
  var bar_x := 26.0
  var bar_y := 102.0
  var bar_w := 230.0
  var bar_h := 9.0
  draw_rect(Rect2(bar_x, bar_y, bar_w, bar_h), Color(0.06, 0.16, 0.22, 0.78))
  if thrust_frac > 0.01:
   draw_rect(Rect2(bar_x, bar_y, bar_w * thrust_frac, bar_h), amber if float(ship.last_thrust_level) > 1.02 else cyan)
  var spd_text := "THR %3.0f%%   SPD %.1f m/s" % [thrust_frac * 100.0, speed_val]
  draw_string(font, Vector2(bar_x, bar_y + 26), spd_text, HORIZONTAL_ALIGNMENT_LEFT, 290, 16, Color("d8f9ff"))
  var row_y := bar_y + 48.0
  if bool(ship.flight_assist):
   draw_string(font, Vector2(bar_x, row_y), "ASSIST ON", HORIZONTAL_ALIGNMENT_LEFT, 160, 14, green)
   row_y += 20.0
  draw_string(font, Vector2(bar_x, row_y), "PROP: %s  ·  DAMP %d%%" % [pmode_txt, damp_pct], HORIZONTAL_ALIGNMENT_LEFT, 340, 14, pmode_col)
  row_y += 20.0
  if not cs2.is_empty():
   var g_done: int = int(cs2.get("gate_index", 0))
   var g_tot: int = int(cs2.get("gate_total", 6))
   var r_done: int = int(cs2.get("range_cleared", 0))
   var r_tot: int = int(cs2.get("range_total", 6))
   draw_string(font, Vector2(bar_x, row_y), "COURSE %d/%d  ·  RANGE %d/%d" % [g_done, g_tot, r_done, r_tot], HORIZONTAL_ALIGNMENT_LEFT, 320, 14, Color("b8eff5"))

class FlightLayoutEditor extends Control:
 var ship
 var font: Font
 var active_pointer := -999
 var drag_name := ""
 var press_pos := Vector2.ZERO
 var drag_offset := Vector2.ZERO
 var saved_center := Vector2.ZERO
 var dragged := false
 var invalid := false
 var selected_name := ""
 var hint_text := "Drag any control to move · Tap two controls to swap/reassign"
 const BAR_BUTTONS := [
  ["CANCEL", 18.0, 140.0],
  ["RESET", 170.0, 140.0],
  ["SWAP PADS", 322.0, 168.0],
  ["DONE", 502.0, 140.0],
 ]

 func _ready():
  mouse_filter = Control.MOUSE_FILTER_STOP
  set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
  font = ThemeDB.fallback_font
  visible = false

 func _hit_control(point: Vector2) -> Control:
  var list: Array[Control] = ship._movable_controls()
  for i in range(list.size() - 1, -1, -1):
   var ctrl: Control = list[i]
   var rect := Rect2(ctrl.position, ctrl.size).grow(6.0)
   if rect.has_point(point):
    return ctrl
  return null

 func _handle_bar_tap(point: Vector2) -> bool:
  if point.y < 14.0 or point.y > 78.0:
   return false
  for entry in BAR_BUTTONS:
   var r := Rect2(float(entry[1]), 18.0, float(entry[2]), 56.0)
   if r.has_point(point):
    var action := str(entry[0])
    if action == "CANCEL":
     ship.cancel_layout_edit()
    elif action == "RESET":
     selected_name = ""
     ship.reset_layout()
     hint_text = "Layout reset to defaults"
    elif action == "SWAP PADS":
     selected_name = ""
     var swapped: bool = ship.swap_flight_pads()
     hint_text = "Pads swapped (Move <-> Turn)" if swapped else "Pads restored to default sides"
    elif action == "DONE":
     ship.finish_layout_edit()
    queue_redraw()
    return true
  return false

 func _on_press(pointer_id: int, point: Vector2):
  if active_pointer != -999:
   return
  if _handle_bar_tap(point):
   return
  var ctrl := _hit_control(point)
  if ctrl == null:
   selected_name = ""
   hint_text = "Drag any control to move · Tap two controls to swap/reassign"
   queue_redraw()
   return
  active_pointer = pointer_id
  drag_name = String(ctrl.name)
  press_pos = point
  saved_center = ctrl.position + ctrl.size * 0.5
  drag_offset = saved_center - point
  dragged = false
  invalid = false
  queue_redraw()

 func _on_move(pointer_id: int, point: Vector2):
  if pointer_id != active_pointer or drag_name.is_empty():
   return
  if not dragged and point.distance_to(press_pos) > 10.0:
   dragged = true
   selected_name = ""
  if not dragged:
   return
  var ctrl: Control = ship.touch_root.get_node_or_null(drag_name) as Control
  if ctrl == null:
   return
  var clamped: Vector2 = ship.clamp_control_center(ctrl, point + drag_offset, size)
  ctrl.position = clamped - ctrl.size * 0.5
  invalid = not ship.control_layout_valid(drag_name, clamped)
  hint_text = "Leave space between controls" if invalid else "Release to place %s" % drag_name
  queue_redraw()

 func _on_release(pointer_id: int, _point: Vector2):
  if pointer_id != active_pointer:
   return
  active_pointer = -999
  if drag_name.is_empty():
   return
  var ctrl: Control = ship.touch_root.get_node_or_null(drag_name) as Control
  if dragged and ctrl != null:
   var center := ctrl.position + ctrl.size * 0.5
   if invalid or not ship.move_control_to(drag_name, center):
    ctrl.position = saved_center - ctrl.size * 0.5
    hint_text = "Placement cancelled — controls cannot overlap"
   else:
    hint_text = "Moved %s · Tap DONE to save" % drag_name
  elif not dragged:
   if selected_name.is_empty():
    selected_name = drag_name
    hint_text = "Selected %s — tap another control to swap/reassign" % selected_name
   elif selected_name == drag_name:
    selected_name = ""
    hint_text = "Selection cleared"
   else:
    var a := selected_name
    var b := drag_name
    selected_name = ""
    if ship.reassign_control_slots(a, b):
     hint_text = "Swapped %s <-> %s" % [a, b]
    else:
     hint_text = "Could not swap %s and %s" % [a, b]
  drag_name = ""
  dragged = false
  invalid = false
  queue_redraw()

 func _gui_input(event):
  if event is InputEventScreenTouch:
   if event.pressed:
    _on_press(event.index, event.position)
   else:
    _on_release(event.index, event.position)
   accept_event()
  elif event is InputEventScreenDrag:
   _on_move(event.index, event.position)
   accept_event()
  elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
   if event.pressed:
    _on_press(-2, event.position)
   else:
    _on_release(-2, event.position)
   accept_event()
  elif event is InputEventMouseMotion:
   _on_move(-2, event.position)
   accept_event()

 func _draw():
  draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.07, 0.11, 0.72))
  # Telemetry safe area box
  var safe := Rect2(12.0, 10.0, 560.0, 148.0)
  draw_rect(safe, Color(0.08, 0.25, 0.32, 0.20))
  draw_rect(safe, Color(0.42, 0.85, 0.94, 0.45), false, 1.5)
  draw_string(font, Vector2(26.0, 142.0), "TELEMETRY AREA", HORIZONTAL_ALIGNMENT_LEFT, 220.0, 12, Color(0.62, 0.88, 0.95, 0.65))

  # Top-left action bar buttons
  for entry in BAR_BUTTONS:
   var label := str(entry[0])
   var rect := Rect2(float(entry[1]), 18.0, float(entry[2]), 56.0)
   var is_done := label == "DONE"
   var is_swap := label == "SWAP PADS"
   var fill := Color(0.08, 0.34, 0.24, 0.95) if is_done else (Color(0.28, 0.18, 0.06, 0.95) if is_swap else Color(0.07, 0.19, 0.26, 0.95))
   var border := Color("5ef2a8") if is_done else (Color("f49e38") if is_swap else Color("68cad8"))
   var style := StyleBoxFlat.new()
   style.bg_color = fill
   style.border_color = border
   style.set_border_width_all(2)
   style.set_corner_radius_all(12)
   draw_style_box(style, rect)
   draw_string(font, Vector2(rect.position.x, rect.position.y + 34.0), label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 16, Color("eefaff"))

  # Center instruction banner
  draw_string(font, Vector2(0.0, 198.0), hint_text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, Color("ffcf71") if invalid or not selected_name.is_empty() else Color("9ff0ff"))

  # Outlines for every movable control
  var list: Array[Control] = ship._movable_controls()
  for ctrl in list:
   var cname := String(ctrl.name)
   var rect := Rect2(ctrl.position, ctrl.size)
   var col := Color("6be8ff")
   var fill := Color(0.06, 0.19, 0.26, 0.38)
   if cname == drag_name and dragged:
    col = Color("ff5c52") if invalid else Color.WHITE
    fill = Color(0.45, 0.10, 0.10, 0.45) if invalid else Color(0.20, 0.45, 0.52, 0.48)
   elif cname == selected_name:
    col = Color("f4b04c")
    fill = Color(0.36, 0.22, 0.06, 0.48)
   draw_rect(rect, fill)
   draw_rect(rect, col, false, 2.5 if (cname == drag_name or cname == selected_name) else 1.5)
   var lbl := cname
   if cname == "TranslationPad":
    lbl = "MOVE PAD"
   elif cname == "RotationPad":
    lbl = "TURN PAD"
   elif cname == "CONTROLS":
    lbl = "SETTINGS"
   draw_string(font, Vector2(rect.position.x - 16.0, rect.position.y + rect.size.y * 0.5 + 5.0), lbl, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x + 32.0, 13, Color("eefaff"))

func _ready():
 if "--test-controls" in OS.get_cmdline_user_args() or OS.get_cmdline_args().has("--script"):
  controls_prefs_path = "user://test-flight-controls.cfg"
 else:
  load_control_prefs()
 gravity_scale = 0.0
 linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
 angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
 linear_damp = 0.0
 angular_damp = 0.0
 can_sleep = false
 continuous_cd = true
 contact_monitor = true
 max_contacts_reported = maxi(max_contacts_reported,4)
 freeze = flight_mode==FlightMode.DOCKED
 _build_touch_controls()
 set_physics_process(true)
 set_process(true)

func load_control_prefs():
 var cfg := ConfigFile.new()
 if cfg.load(controls_prefs_path) != OK:
  return
 for key in ["invert_forward", "invert_strafe", "invert_vertical", "invert_pitch", "invert_yaw", "invert_roll"]:
  control_prefs[key] = bool(cfg.get_value("flight", key, false))
 control_prefs["thrust_scale"] = clampf(float(cfg.get_value("flight", "thrust_scale", 1.0)), 0.5, 1.5)
 control_prefs["rotation_scale"] = clampf(float(cfg.get_value("flight", "rotation_scale", 1.0)), 0.20, 1.5)
 control_prefs["rotation_damping"] = clampf(float(cfg.get_value("flight", "rotation_damping", 0.5)), 0.0, 1.0)
 control_prefs["voice_tutorial"] = bool(cfg.get_value("flight", "voice_tutorial", true))
 var pmode: String = str(cfg.get_value("flight", "propulsion_mode", "cruise"))
 control_prefs["propulsion_mode"] = pmode if pmode in ["cruise", "coupled", "newtonian"] else "cruise"
 var hview: String = str(cfg.get_value("flight", "hud_view", "tactical"))
 control_prefs["hud_view"] = hview if hview in ["tactical", "classic", "minimal"] else "tactical"
 var cview: String = str(cfg.get_value("flight", "camera_view", "cockpit"))
 control_prefs["camera_view"] = cview if cview in ["cockpit", "chase"] else "cockpit"
 control_prefs["flight_assist"] = bool(cfg.get_value("flight", "flight_assist", false))
 flight_assist = bool(control_prefs["flight_assist"])
 swap_pads = bool(cfg.get_value("flight", "swap_pads", false))
 control_layout.clear()
 if cfg.has_section("layout"):
  for key in cfg.get_section_keys("layout"):
   var val: Variant = cfg.get_value("layout", key)
   if val is Vector2 and is_finite(val.x) and is_finite(val.y):
    control_layout[String(key)] = val
 _layout_touch_controls()
 _refresh_controls_panel()
 _refresh_readout()

func snapshot_control_settings() -> Dictionary:
 return {
  "control_prefs": control_prefs.duplicate(true),
  "swap_pads": swap_pads,
  "control_layout": control_layout.duplicate(true),
 }

func apply_control_settings(data: Dictionary, persist := true) -> void:
 if data.has("control_prefs") and data.control_prefs is Dictionary:
  var incoming: Dictionary = data.control_prefs
  for key in ["invert_forward", "invert_strafe", "invert_vertical", "invert_pitch", "invert_yaw", "invert_roll"]:
   if incoming.has(key):
    control_prefs[key] = bool(incoming[key])
  if incoming.has("thrust_scale"):
   control_prefs["thrust_scale"] = clampf(snappedf(float(incoming["thrust_scale"]), 0.05), 0.5, 1.5)
  if incoming.has("rotation_scale"):
   control_prefs["rotation_scale"] = clampf(snappedf(float(incoming["rotation_scale"]), 0.05), 0.20, 1.5)
  if incoming.has("rotation_damping"):
   control_prefs["rotation_damping"] = clampf(snappedf(float(incoming["rotation_damping"]), 0.05), 0.0, 1.0)
  if incoming.has("voice_tutorial"):
   control_prefs["voice_tutorial"] = bool(incoming["voice_tutorial"])
  if incoming.has("propulsion_mode"):
   var pmode: String = str(incoming["propulsion_mode"])
   control_prefs["propulsion_mode"] = pmode if pmode in ["cruise", "coupled", "newtonian"] else "cruise"
  if incoming.has("hud_view"):
   var hview: String = str(incoming["hud_view"])
   control_prefs["hud_view"] = hview if hview in ["tactical", "classic", "minimal"] else "tactical"
  if incoming.has("camera_view"):
   var cview: String = str(incoming["camera_view"])
   control_prefs["camera_view"] = cview if cview in ["cockpit", "chase"] else "cockpit"
   camera_view_changed.emit(str(control_prefs["camera_view"]))
  if incoming.has("flight_assist"):
   control_prefs["flight_assist"] = bool(incoming["flight_assist"])
   flight_assist = bool(control_prefs["flight_assist"])
 if data.has("swap_pads"):
  swap_pads = bool(data["swap_pads"])
 if data.has("control_layout") and data.control_layout is Dictionary:
  control_layout.clear()
  for key in data.control_layout:
   var val: Variant = data.control_layout[key]
   if val is Vector2 and is_finite(val.x) and is_finite(val.y):
    control_layout[String(key)] = val
 if persist:
  save_control_prefs()
 _layout_touch_controls()
 _refresh_controls_panel()
 _refresh_readout()
 if data.has("control_prefs") and data.control_prefs is Dictionary and data.control_prefs.has("voice_tutorial"):
  voice_tutorial_changed.emit(bool(control_prefs["voice_tutorial"]))

func cycle_propulsion_mode() -> String:
 var current: String = str(control_prefs.get("propulsion_mode", "cruise"))
 var next: String = "coupled" if current == "cruise" else ("newtonian" if current == "coupled" else "cruise")
 set_control_pref("propulsion_mode", next)
 return next

func cycle_hud_view() -> String:
 var current: String = str(control_prefs.get("hud_view", "tactical"))
 var next: String = "classic" if current == "tactical" else ("minimal" if current == "classic" else "tactical")
 set_control_pref("hud_view", next)
 return next

func cycle_camera_view() -> String:
 var current: String = str(control_prefs.get("camera_view", "cockpit"))
 var next: String = "chase" if current == "cockpit" else "cockpit"
 set_control_pref("camera_view", next)
 return next

func save_control_prefs() -> bool:
 var cfg := ConfigFile.new()
 for key in control_prefs:
  cfg.set_value("flight", key, control_prefs[key])
 cfg.set_value("flight", "swap_pads", swap_pads)
 for key in control_layout:
  cfg.set_value("layout", String(key), control_layout[key])
 return cfg.save(controls_prefs_path) == OK

func reset_layout():
 control_layout.clear()
 swap_pads = false
 save_control_prefs()
 _layout_touch_controls()
 _refresh_controls_panel()
 if is_instance_valid(layout_editor):
  layout_editor.queue_redraw()

func swap_flight_pads() -> bool:
 swap_pads = not swap_pads
 if control_layout.has("TranslationPad") or control_layout.has("RotationPad"):
  var vp_size := _view_size()
  var defaults := _default_control_positions(vp_size)
  var t_norm: Vector2 = control_layout.get("TranslationPad", (defaults["RotationPad"] + translation_pad.size * 0.5) / vp_size if is_instance_valid(translation_pad) else Vector2(0.1, 0.8))
  var r_norm: Vector2 = control_layout.get("RotationPad", (defaults["TranslationPad"] + rotation_pad.size * 0.5) / vp_size if is_instance_valid(rotation_pad) else Vector2(0.9, 0.8))
  control_layout["TranslationPad"] = r_norm
  control_layout["RotationPad"] = t_norm
 save_control_prefs()
 _layout_touch_controls()
 _refresh_controls_panel()
 if is_instance_valid(layout_editor):
  layout_editor.queue_redraw()
 return swap_pads

func _view_size() -> Vector2:
 var vp := get_viewport()
 if vp:
  var s := vp.get_visible_rect().size
  if s.x >= 100.0 and s.y >= 100.0:
   return s
 return Vector2(1280.0, 720.0)

func _movable_controls() -> Array[Control]:
 var list: Array[Control] = []
 if not is_instance_valid(touch_root):
  return list
 for cname in ["TranslationPad", "RotationPad", "FIRE", "BOOST", "UP", "DOWN", "ROLL−", "ROLL+", "BRAKE", "HUDVIEW", "AUTODOCK", "CONTROLS", "COURSE", "ASSIST", "LAUNCH", "DOCK", "SAVEFLIGHT"]:
  var ctrl := touch_root.get_node_or_null(cname) as Control
  if ctrl != null and ctrl.visible:
   list.append(ctrl)
 return list

func _default_control_positions(s: Vector2) -> Dictionary:
 var pos := {}
 var left_pad_pos := Vector2(24.0, s.y - 212.0)
 var right_pad_pos := Vector2(s.x - 212.0, s.y - 212.0)
 pos["TranslationPad"] = right_pad_pos if swap_pads else left_pad_pos
 pos["RotationPad"] = left_pad_pos if swap_pads else right_pad_pos
 pos["FIRE"] = Vector2(s.x - 204.0, s.y - 274.0)
 var cx := s.x * 0.5
 pos["BOOST"] = Vector2(cx - 52.0, s.y - 268.0)
 pos["UP"] = Vector2(cx - 52.0, s.y - 214.0)
 pos["DOWN"] = Vector2(cx - 52.0, s.y - 160.0)
 pos["ROLL−"] = Vector2(cx - 156.0, s.y - 106.0)
 pos["ROLL+"] = Vector2(cx + 58.0, s.y - 106.0)
 pos["BRAKE"] = Vector2(cx - 52.0, s.y - 54.0)
 pos["AUTODOCK"] = Vector2(cx - 73.0, s.y - 324.0)
 var x := s.x - 20.0
 for btn in [save_button, dock_button, launch_button, assist_button, course_button, hud_button, controls_button]:
  if is_instance_valid(btn):
   x -= btn.size.x
   pos[String(btn.name)] = Vector2(x, 20.0)
   x -= 8.0
 return pos

func clamp_control_center(ctrl: Control, center: Vector2, view_size: Vector2) -> Vector2:
 var half := ctrl.size * 0.5
 var pad := Vector2(12.0, 12.0)
 return center.clamp(half + pad, (view_size - half - pad).max(half + pad))

func control_layout_valid(ctrl_name: String, center: Vector2) -> bool:
 if not is_instance_valid(touch_root):
  return false
 var ctrl := touch_root.get_node_or_null(ctrl_name) as Control
 if ctrl == null:
  return false
 var rect := Rect2(center - ctrl.size * 0.5, ctrl.size).grow(4.0)
 var safe := Rect2(12.0, 10.0, 560.0, 148.0)
 if rect.intersects(safe):
  return false
 for other in _movable_controls():
  if String(other.name) == ctrl_name:
   continue
  var orect := Rect2(other.position, other.size).grow(2.0)
  if rect.intersects(orect):
   return false
 return true

func move_control_to(ctrl_name: String, center: Vector2) -> bool:
 if not is_instance_valid(touch_root):
  return false
 var ctrl := touch_root.get_node_or_null(ctrl_name) as Control
 if ctrl == null:
  return false
 var s := _view_size()
 var clamped := clamp_control_center(ctrl, center, s)
 if not control_layout_valid(ctrl_name, clamped):
  return false
 control_layout[ctrl_name] = clamped / s
 ctrl.position = clamped - ctrl.size * 0.5
 if not layout_edit_mode:
  save_control_prefs()
 if is_instance_valid(layout_editor):
  layout_editor.queue_redraw()
 return true

func reassign_control_slots(name_a: String, name_b: String) -> bool:
 if name_a == name_b or not is_instance_valid(touch_root):
  return false
 var ctrl_a := touch_root.get_node_or_null(name_a) as Control
 var ctrl_b := touch_root.get_node_or_null(name_b) as Control
 if ctrl_a == null or ctrl_b == null:
  return false
 var s := _view_size()
 var ca := clamp_control_center(ctrl_a, ctrl_b.position + ctrl_b.size * 0.5, s)
 var cb := clamp_control_center(ctrl_b, ctrl_a.position + ctrl_a.size * 0.5, s)
 control_layout[name_a] = ca / s
 control_layout[name_b] = cb / s
 _layout_touch_controls()
 if not layout_edit_mode:
  save_control_prefs()
 if is_instance_valid(layout_editor):
  layout_editor.queue_redraw()
 return true

func clear_touch_inputs():
 touch_actions.clear()
 touch_translation = Vector2.ZERO
 touch_rotation = Vector2.ZERO
 if translation_pad is FlightControlPad:
  (translation_pad as FlightControlPad).value = Vector2.ZERO
  (translation_pad as FlightControlPad).finger = -1
  (translation_pad as FlightControlPad).queue_redraw()
 if rotation_pad is FlightControlPad:
  (rotation_pad as FlightControlPad).value = Vector2.ZERO
  (rotation_pad as FlightControlPad).finger = -1
  (rotation_pad as FlightControlPad).queue_redraw()

func enter_layout_edit():
 if not is_instance_valid(layout_editor):
  return
 clear_touch_inputs()
 layout_backup = control_layout.duplicate(true)
 swap_pads_backup = swap_pads
 layout_edit_mode = true
 if is_instance_valid(controls_panel):
  controls_panel.visible = false
 layout_editor.visible = true
 layout_editor.queue_redraw()

func cancel_layout_edit():
 control_layout = layout_backup.duplicate(true)
 swap_pads = swap_pads_backup
 layout_edit_mode = false
 if is_instance_valid(layout_editor):
  layout_editor.visible = false
 _layout_touch_controls()
 if external_settings_handler:
  settings_requested.emit(1)
 else:
  toggle_controls_panel(1)

func finish_layout_edit() -> bool:
 layout_edit_mode = false
 if is_instance_valid(layout_editor):
  layout_editor.visible = false
 var ok := save_control_prefs()
 _layout_touch_controls()
 _refresh_controls_panel()
 return ok

func set_control_pref(key: String, value: Variant, persist := true):
 if not control_prefs.has(key):
  return
 if key == "thrust_scale":
  control_prefs[key] = clampf(snappedf(float(value), 0.05), 0.50, 1.50)
 elif key == "rotation_scale":
  control_prefs[key] = clampf(snappedf(float(value), 0.05), 0.20, 1.50)
 elif key == "rotation_damping":
  control_prefs[key] = clampf(snappedf(float(value), 0.05), 0.00, 1.00)
 elif key == "propulsion_mode":
  var pmode: String = str(value)
  control_prefs[key] = pmode if pmode in ["cruise", "coupled", "newtonian"] else "cruise"
 elif key == "hud_view":
  var hview: String = str(value)
  control_prefs[key] = hview if hview in ["tactical", "classic", "minimal"] else "tactical"
 elif key == "camera_view":
  var cview: String = str(value)
  control_prefs[key] = cview if cview in ["cockpit", "chase"] else "cockpit"
 else:
  control_prefs[key] = bool(value)
  if key == "flight_assist":
   flight_assist = bool(control_prefs[key])
 if persist:
  save_control_prefs()
 _refresh_controls_panel()
 _refresh_readout()
 if key == "voice_tutorial":
  voice_tutorial_changed.emit(bool(control_prefs[key]))
 elif key == "camera_view":
  camera_view_changed.emit(str(control_prefs[key]))

func toggle_control_pref(key: String) -> bool:
 if not control_prefs.has(key) or key in ["thrust_scale", "rotation_scale", "rotation_damping", "propulsion_mode", "hud_view", "camera_view"]:
  return false
 var next := not bool(control_prefs[key])
 set_control_pref(key, next)
 return next

func step_control_scale(key: String, delta: float) -> float:
 if key == "thrust_scale":
  var next := clampf(snappedf(float(control_prefs[key]) + delta, 0.05), 0.50, 1.50)
  set_control_pref(key, next)
  return next
 elif key == "rotation_scale":
  var next := clampf(snappedf(float(control_prefs[key]) + delta, 0.05), 0.20, 1.50)
  set_control_pref(key, next)
  return next
 elif key == "rotation_damping":
  var next := clampf(snappedf(float(control_prefs.get(key, 0.5)) + delta, 0.05), 0.00, 1.00)
  set_control_pref(key, next)
  return next
 return 1.0

func reset_control_prefs():
 control_prefs = {
  "invert_forward": false,
  "invert_strafe": false,
  "invert_vertical": false,
  "invert_pitch": false,
  "invert_yaw": false,
  "invert_roll": false,
  "thrust_scale": 1.0,
  "rotation_scale": 1.0,
  "rotation_damping": 0.5,
  "voice_tutorial": true,
  "propulsion_mode": "cruise",
  "flight_assist": false,
  "hud_view": "tactical",
  "camera_view": "cockpit",
 }
 flight_assist = false
 save_control_prefs()
 _refresh_controls_panel()
 _refresh_readout()
 voice_tutorial_changed.emit(true)
 camera_view_changed.emit("cockpit")

func show_hit_marker():
 hit_marker_timer = 0.22

func set_home_transform(home: Transform3D):
 home_transform = Transform3D(home.basis.orthonormalized(),home.origin)

func set_control(thrust: Vector3, rotation: Vector3, brake := false, boost := false):
 control_thrust = thrust.limit_length(1.0)
 control_rotation = rotation.limit_length(1.0)
 control_brake = bool(brake)
 control_boost = bool(boost)

func _button_down(name: String, value: bool):
 touch_actions[name] = value

func _button_value(name: String) -> float:
 return 1.0 if bool(touch_actions.get(name,false)) else 0.0

func _keyboard_thrust() -> Vector3:
 return Vector3(
  int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),
  int(Input.is_key_pressed(KEY_SPACE))-int(Input.is_key_pressed(KEY_CTRL)),
  int(Input.is_key_pressed(KEY_W))-int(Input.is_key_pressed(KEY_S))
 )

func _keyboard_rotation() -> Vector3:
 return Vector3(
  int(Input.is_key_pressed(KEY_UP))-int(Input.is_key_pressed(KEY_DOWN)),
  int(Input.is_key_pressed(KEY_RIGHT))-int(Input.is_key_pressed(KEY_LEFT)),
  int(Input.is_key_pressed(KEY_C))-int(Input.is_key_pressed(KEY_Z))
 )

func _physics_process(dt: float):
 fire_cooldown = maxf(0.0, fire_cooldown - dt)
 hit_marker_timer = maxf(0.0, hit_marker_timer - dt)
 if flight_mode==FlightMode.FREE and not freeze:
  var panel_open: bool = is_instance_valid(controls_panel) and controls_panel.visible
  var thrust := control_thrust+_keyboard_thrust()
  var rotation := control_rotation+_keyboard_rotation()
  var manual_braking := control_brake or _button_value("brake")>0.0 or Input.is_key_pressed(KEY_X)
  if auto_dock_active:
   var raw_t := thrust + Vector3(touch_translation.x, _button_value("up") - _button_value("down"), touch_translation.y)
   var raw_r := rotation + Vector3(touch_rotation.y, touch_rotation.x, _button_value("roll_right") - _button_value("roll_left"))
   if raw_t.length() > 0.20 or raw_r.length() > 0.20 or manual_braking:
    cancel_auto_dock()
   else:
    var b_home: Basis = home_transform.basis.orthonormalized()
    var lp: Vector3 = b_home.inverse() * (global_position - home_transform.origin)
    var target_local := Vector3.ZERO
    if lp.z < -26.0 and (absf(lp.x) > 2.4 or absf(lp.y - 0.5) > 1.2):
     target_local = Vector3(0.0, 0.5, minf(lp.z + 3.5, -28.0))
    var target_world: Vector3 = home_transform.origin + b_home * target_local
    var to_tgt: Vector3 = target_world - global_position
    var dist_home: float = (home_transform.origin - global_position).length()
    var desired_spd: float = clampf(dist_home * 0.24, 1.35, 7.5)
    var desired_vel: Vector3 = to_tgt.normalized() * desired_spd if to_tgt.length() > 0.25 else Vector3.ZERO
    var acc := ((desired_vel - linear_velocity) * 2.4).limit_length(10.0)
    apply_central_force(acc * mass)
    last_thrust_level = clampf(acc.length() / MAX_THRUST_ACCEL, 0.0, 1.0)
    # Orient smoothly to closest nose-out (-Z) or nose-in (+Z) heading with exact Bay 01 +Y UP.
    var q_ship := global_basis.orthonormalized().get_rotation_quaternion()
    var q_out := b_home.get_rotation_quaternion()
    var q_in := (b_home * Basis(Vector3.UP, PI)).get_rotation_quaternion()
    var q_target := q_out if q_ship.angle_to(q_out) <= q_ship.angle_to(q_in) else q_in
    var q_err := q_target * q_ship.inverse()
    if q_err.w < 0.0:
     q_err = -q_err
    var err_ang := q_err.get_angle()
    var desired_ang := Vector3.ZERO
    if err_ang > 0.004:
     desired_ang = q_err.get_axis() * clampf(err_ang * 2.8, 0.0, 1.35)
    angular_velocity = angular_velocity.move_toward(desired_ang, 3.6 * dt)
    if can_dock(home_transform) and lp.length() <= 4.5:
     auto_dock_active = false
     auto_dock_changed.emit(false)
     dock_requested.emit()
    _refresh_readout()
    if is_instance_valid(hud_reticle) and is_instance_valid(touch_layer) and touch_layer.visible:
     hud_reticle.queue_redraw()
    return
  var prop_mode: String = str(control_prefs.get("propulsion_mode", "cruise"))
  var tx: float = touch_translation.x
  var ty: float = touch_translation.y
  if prop_mode != "newtonian":
   if absf(tx) < 0.14 and absf(ty) > 0.22:
    tx = 0.0
   elif absf(ty) < 0.14 and absf(tx) > 0.22:
    ty = 0.0
  thrust += Vector3(tx,_button_value("up")-_button_value("down"),ty)
  var r_vec := touch_rotation
  var r_mag := r_vec.length()
  if r_mag <= ROTATION_DEADZONE:
   r_vec = Vector2.ZERO
  else:
   var norm_mag := clampf((r_mag - ROTATION_DEADZONE) / (1.0 - ROTATION_DEADZONE), 0.0, 1.0)
   r_vec = (r_vec / r_mag) * pow(norm_mag, ROTATION_EXPO)
   if prop_mode != "newtonian":
    if absf(r_vec.x) < 0.10 and absf(r_vec.y) > 0.24:
     r_vec.x = 0.0
    elif absf(r_vec.y) < 0.10 and absf(r_vec.x) > 0.24:
     r_vec.y = 0.0
  rotation += Vector3(r_vec.y,r_vec.x,_button_value("roll_right")-_button_value("roll_left"))
  # Apply adjustable control sense (direction & propulsion) before clamping.
  thrust.x *= -1.0 if bool(control_prefs.invert_strafe) else 1.0
  thrust.y *= -1.0 if bool(control_prefs.invert_vertical) else 1.0
  thrust.z *= -1.0 if bool(control_prefs.invert_forward) else 1.0
  rotation.x *= -1.0 if bool(control_prefs.invert_pitch) else 1.0
  rotation.y *= 1.0 if bool(control_prefs.invert_yaw) else -1.0
  rotation.z *= 1.0 if bool(control_prefs.invert_roll) else -1.0
  thrust = thrust.limit_length(1.0)
  rotation = rotation.limit_length(1.0)
  var boost := control_boost or _button_value("boost")>0.0 or Input.is_key_pressed(KEY_SHIFT)
  last_thrust_level = clampf(thrust.length()*(1.5 if boost else 1.0),0.0,1.5)
  var accel := MAX_THRUST_ACCEL*ship_thrust_mult*float(control_prefs.thrust_scale)*(BOOST_MULTIPLIER if boost else 1.0)*(0.68 if tutorial_limiter else 1.0)
  var local_force := Vector3(thrust.x,thrust.y,-thrust.z)*(mass*accel)
  if local_force.length_squared()>0.001:
   apply_central_force(global_basis.orthonormalized()*local_force)
  var braking := control_brake or _button_value("brake")>0.0 or Input.is_key_pressed(KEY_X)
  if braking:
   var speed := linear_velocity.length()
   if speed>0.001:
    var brake := minf(BRAKE_ACCEL,speed/maxf(dt,0.001))
    apply_central_force(-linear_velocity/speed*(mass*brake))
   angular_velocity = angular_velocity.move_toward(Vector3.ZERO,ANGULAR_ACCEL*3.0*dt)
  elif prop_mode != "newtonian":
   var b_ortho: Basis = global_basis.orthonormalized()
   var local_vel: Vector3 = b_ortho.inverse() * linear_velocity
   if absf(thrust.x) < 0.08 and absf(local_vel.x) > 0.001:
    local_vel.x = move_toward(local_vel.x, 0.0, 14.0 * dt)
   if absf(thrust.y) < 0.08 and absf(local_vel.y) > 0.001:
    local_vel.y = move_toward(local_vel.y, 0.0, 14.0 * dt)
   if prop_mode == "coupled" and absf(thrust.z) < 0.08 and absf(local_vel.z) > 0.001:
    local_vel.z = move_toward(local_vel.z, 0.0, 10.0 * dt)
   linear_velocity = b_ortho * local_vel
  elif tutorial_limiter and thrust.length_squared()<0.001:
   linear_velocity = linear_velocity.move_toward(Vector3.ZERO,0.85*dt)
  var rot_scale: float = clampf(float(control_prefs.get("rotation_scale", 1.0)), 0.20, 1.50)
  var rot_damp: float = clampf(float(control_prefs.get("rotation_damping", 0.5)), 0.0, 1.0)
  var rot_accel := ANGULAR_ACCEL * ship_turn_mult * rot_scale * (0.68 if tutorial_limiter else 1.0)
  var max_spin := minf((TUTORIAL_MAX_SPIN if tutorial_limiter else BASE_MAX_ANGULAR_SPEED) * clampf(0.40 + 0.60 * rot_scale, 0.40, 1.20), MAX_ANGULAR_SPEED)
  var b_rot: Basis = global_basis.orthonormalized()
  var local_ang: Vector3 = b_rot.inverse() * angular_velocity
  local_ang += rotation * rot_accel * dt
  var eff_damp: float = maxf(rot_damp, 0.70) if (flight_assist or tutorial_limiter) else rot_damp
  if not braking and eff_damp > 0.001:
   var active_viscous: float = eff_damp * 0.90
   var release_viscous: float = eff_damp * 3.60
   var release_brake: float = eff_damp * 1.80
   for axis in 3:
    if absf(rotation[axis]) >= 0.04:
     local_ang[axis] *= exp(-active_viscous * dt)
    elif absf(local_ang[axis]) > 0.0001:
     local_ang[axis] *= exp(-release_viscous * dt)
     local_ang[axis] = move_toward(local_ang[axis], 0.0, release_brake * dt)
  angular_velocity = (b_rot * local_ang).limit_length(max_spin)
  var speed_cap := (TUTORIAL_BOOST_MAX_SPEED if boost else TUTORIAL_MAX_SPEED) if tutorial_limiter else MAX_SPEED
  if linear_velocity.length()>speed_cap:
   linear_velocity = linear_velocity.limit_length(speed_cap)
  if not panel_open and not layout_edit_mode and (_button_value("fire")>0.0 or Input.is_key_pressed(KEY_J)):
   request_fire()
 else:
  last_thrust_level = 0.0
 _refresh_readout()
 if is_instance_valid(hud_reticle) and is_instance_valid(touch_layer) and touch_layer.visible:
  hud_reticle.queue_redraw()

func set_touch_control(translation: Vector2, vertical: float, rotation: Vector2, roll: float, brake := false, boost := false):
 # Test and host API for the same axes the on-screen pads produce.
 touch_actions["up"] = vertical>0.0
 touch_actions["down"] = vertical<0.0
 touch_actions["roll_right"] = roll>0.0
 touch_actions["roll_left"] = roll<0.0
 touch_actions["brake"] = brake
 touch_actions["boost"] = boost
 touch_translation = Vector2(translation.x,clampf(translation.y,-1.0,1.0)).limit_length(1.0)
 touch_rotation = Vector2(rotation.x,clampf(rotation.y,-1.0,1.0)).limit_length(1.0)
 if translation_pad is FlightControlPad:
  (translation_pad as FlightControlPad).set_axis(Vector2(touch_translation.x,-touch_translation.y))
 if rotation_pad is FlightControlPad:
  (rotation_pad as FlightControlPad).set_axis(Vector2(touch_rotation.x,-touch_rotation.y))

func _dock_alignment_rad(home: Transform3D) -> float:
 var q_ship := global_basis.orthonormalized().get_rotation_quaternion()
 var q_out := home.basis.orthonormalized().get_rotation_quaternion()
 var q_in := (home.basis.orthonormalized() * Basis(Vector3.UP, PI)).get_rotation_quaternion()
 return minf(q_ship.angle_to(q_out), q_ship.angle_to(q_in))

func dock_blocker_reason(home: Transform3D) -> String:
 if flight_mode != FlightMode.FREE:
  return ""
 var dist := global_position.distance_to(home.origin)
 if dist > DOCK_DISTANCE:
  return "Move closer (%.0f m / 18 m)" % dist
 var spd := linear_velocity.length()
 if spd > DOCK_SPEED:
  return "Slow under 2.2 m/s (now %.1f)" % spd
 if angular_velocity.length() > DOCK_SPIN:
  return "Steady rotation (tap BRAKE)"
 if _dock_alignment_rad(home) > DOCK_ALIGNMENT_RAD:
  return "Level pitch & roll to align with Bay 01"
 return ""

func flight_readout(home: Transform3D) -> Dictionary:
 var home_delta := home.origin-global_position
 var local_bearing := global_basis.orthonormalized().inverse()*home_delta.normalized() if home_delta.length_squared()>0.000001 else Vector3.ZERO
 var velocity_in_home_frame := home.basis.orthonormalized().inverse()*linear_velocity
 return {
  "speed_mps": linear_velocity.length(),
  "relative_velocity": velocity_in_home_frame,
  "home_distance_m": home_delta.length(),
  "home_bearing_world": home_delta.normalized() if home_delta.length_squared()>0.000001 else Vector3.ZERO,
  "home_bearing_local": local_bearing,
  "bearing_yaw_deg": rad_to_deg(atan2(local_bearing.x,-local_bearing.z)),
  "bearing_pitch_deg": rad_to_deg(asin(clampf(local_bearing.y,-1.0,1.0))),
  "dock_alignment_deg": rad_to_deg(_dock_alignment_rad(home)),
  "dock_ready": can_dock(home)
 }

func can_auto_dock(home: Transform3D) -> bool:
 if flight_mode != FlightMode.FREE:
  return false
 var b_home: Basis = home.basis.orthonormalized()
 var lp: Vector3 = b_home.inverse() * (global_position - home.origin)
 var dist: float = global_position.distance_to(home.origin)
 return dist <= AUTO_DOCK_DISTANCE and lp.z < 12.0 and Vector2(lp.x, lp.y).length() <= AUTO_DOCK_LATERAL

func start_auto_dock() -> bool:
 if not can_auto_dock(home_transform):
  return false
 if not auto_dock_active:
  auto_dock_active = true
  auto_dock_changed.emit(true)
  _refresh_readout()
 return true

func cancel_auto_dock() -> void:
 if auto_dock_active:
  auto_dock_active = false
  auto_dock_changed.emit(false)
  _refresh_readout()

func toggle_auto_dock() -> bool:
 if auto_dock_active:
  cancel_auto_dock()
  return false
 return start_auto_dock()

func can_dock(home: Transform3D) -> bool:
 return flight_mode==FlightMode.FREE and global_position.distance_to(home.origin)<=DOCK_DISTANCE and linear_velocity.length()<=DOCK_SPEED and angular_velocity.length()<=DOCK_SPIN and _dock_alignment_rad(home)<=DOCK_ALIGNMENT_RAD

func dock(home: Transform3D) -> bool:
 if not can_dock(home):
  return false
 auto_dock_active = false
 global_transform = Transform3D(home.basis.orthonormalized(),home.origin)
 linear_velocity = Vector3.ZERO
 angular_velocity = Vector3.ZERO
 control_thrust = Vector3.ZERO
 control_rotation = Vector3.ZERO
 clear_touch_inputs()
 freeze = true
 flight_mode = FlightMode.DOCKED
 flight_mode_changed.emit(flight_mode)
 return true

func undock(initial_velocity := Vector3.ZERO) -> bool:
 if flight_mode!=FlightMode.DOCKED:
  return false
 freeze = false
 sleeping = false
 flight_mode = FlightMode.FREE
 linear_velocity = initial_velocity if initial_velocity.length_squared()>0.0 else -global_basis.z*1.5
 angular_velocity = Vector3.ZERO
 flight_mode_changed.emit(flight_mode)
 return true

func request_dock():
 if flight_mode==FlightMode.FREE:
  dock_requested.emit()

func request_launch():
 if launch_enabled and flight_mode==FlightMode.DOCKED:
  launch_requested.emit()

func set_launch_enabled(enabled: bool):
 launch_enabled = enabled
 if is_instance_valid(launch_button):
  launch_button.visible = launch_enabled

func toggle_flight_assist() -> bool:
 flight_assist = not flight_assist
 control_prefs["flight_assist"] = flight_assist
 save_control_prefs()
 _refresh_controls_panel()
 _refresh_readout()
 return flight_assist

func request_save():
 save_requested.emit()

func request_recover():
 recover_requested.emit()

func apply_ship_profile(spec: Dictionary) -> void:
 mass = maxf(100.0, float(spec.get("mass", 1800.0)))
 ship_thrust_mult = clampf(float(spec.get("thrust_mult", 1.0)), 0.25, 3.0)
 ship_turn_mult = clampf(float(spec.get("turn_mult", 1.0)), 0.25, 3.0)
 max_hull_health = maxf(20.0, float(spec.get("hull_hp", 100.0)))
 hull_health = max_hull_health if flight_mode == FlightMode.DOCKED else clampf(hull_health, 0.0, max_hull_health)

func apply_turret_profile(tspec: Dictionary) -> void:
 ship_fire_cooldown = clampf(float(tspec.get("cooldown", 0.22)), 0.08, 2.0)

func request_fire():
 if fire_cooldown > 0.0:
  return
 fire_cooldown = ship_fire_cooldown
 fire_requested.emit()

func request_course_toggle():
 course_toggle_requested.emit()

func toggle_controls_panel(force_state := -1) -> bool:
 if external_settings_handler:
  if force_state != 0:
   clear_touch_inputs()
  settings_requested.emit(force_state)
  return force_state != 0
 if not is_instance_valid(controls_panel):
  return false
 if force_state == 0:
  controls_panel.visible = false
 elif force_state == 1:
  controls_panel.visible = true
 else:
  controls_panel.visible = not controls_panel.visible
 if controls_panel.visible:
  var s := _view_size()
  var w := minf(780.0, maxf(s.x - 32.0, 560.0))
  var h := minf(610.0, maxf(s.y - 32.0, 440.0))
  controls_panel.offset_left = -w * 0.5
  controls_panel.offset_right = w * 0.5
  controls_panel.offset_top = -h * 0.5
  controls_panel.offset_bottom = h * 0.5
  clear_touch_inputs()
 _refresh_controls_panel()
 return controls_panel.visible

func select_controls_tab(tab_id: String):
 if not controls_tab_pages.has(tab_id):
  return
 controls_tab = tab_id
 _refresh_controls_panel()

func _unhandled_input(event):
 if layout_edit_mode:
  return
 if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
  if not touch_enabled and flight_mode == FlightMode.FREE and is_instance_valid(touch_layer) and touch_layer.visible:
   if not (is_instance_valid(controls_panel) and controls_panel.visible):
    request_fire()
  return
 if not event is InputEventKey or not event.pressed or event.echo:
  return
 match event.keycode:
  KEY_F:
   request_launch()
   get_viewport().set_input_as_handled()
  KEY_T:
   request_dock()
   get_viewport().set_input_as_handled()
  KEY_K:
   request_save()
   get_viewport().set_input_as_handled()
  KEY_V:
   toggle_flight_assist()
   get_viewport().set_input_as_handled()
  KEY_J, KEY_ENTER:
   request_fire()
   get_viewport().set_input_as_handled()
  KEY_O:
   toggle_controls_panel()
   get_viewport().set_input_as_handled()
  KEY_G:
   request_course_toggle()
   get_viewport().set_input_as_handled()
  KEY_H:
   cycle_hud_view()
   get_viewport().set_input_as_handled()
  KEY_P:
   cycle_camera_view()
   get_viewport().set_input_as_handled()
  KEY_E:
   toggle_auto_dock()
   get_viewport().set_input_as_handled()

func snapshot() -> Dictionary:
 return {
  "version": SAVE_VERSION,
  "flight_mode": flight_mode,
  "transform": transform,
  "home_transform": home_transform,
  "linear_velocity": linear_velocity,
  "angular_velocity": angular_velocity,
  "hull_health": hull_health
 }

func _finite_vector(v: Vector3) -> bool:
 return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)

func _finite_transform(t: Transform3D) -> bool:
 return _finite_vector(t.origin) and _finite_vector(t.basis.x) and _finite_vector(t.basis.y) and _finite_vector(t.basis.z) and absf(t.basis.determinant())>0.0001

func valid(data: Variant) -> bool:
 if not data is Dictionary or not data.has_all(["version","flight_mode","transform","home_transform","linear_velocity","angular_velocity","hull_health"]):
  return false
 if data.version!=SAVE_VERSION or not (data.flight_mode is int) or data.flight_mode not in [FlightMode.DOCKED,FlightMode.FREE]:
  return false
 if not data.transform is Transform3D or not _finite_transform(data.transform):
  return false
 if not data.home_transform is Transform3D or not _finite_transform(data.home_transform):
  return false
 if not data.linear_velocity is Vector3 or not _finite_vector(data.linear_velocity) or data.linear_velocity.length()>MAX_SPEED:
  return false
 if not data.angular_velocity is Vector3 or not _finite_vector(data.angular_velocity) or data.angular_velocity.length()>MAX_ANGULAR_SPEED+0.01:
  return false
 if not (data.hull_health is float or data.hull_health is int) or not is_finite(float(data.hull_health)) or float(data.hull_health)<0.0 or float(data.hull_health)>250.0:
  return false
 return true

func restore(data: Variant) -> bool:
 if not valid(data):
  return false
 transform = data.transform
 home_transform = data.home_transform
 linear_velocity = data.linear_velocity
 angular_velocity = data.angular_velocity
 hull_health = float(data.hull_health)
 flight_mode = int(data.flight_mode)
 freeze = flight_mode==FlightMode.DOCKED
 sleeping = false
 control_thrust = Vector3.ZERO
 control_rotation = Vector3.ZERO
 control_brake = false
 control_boost = false
 clear_touch_inputs()
 return true

func _set_button_style(button: Button, border: Color, fill: Color):
 if not is_instance_valid(button):
  return
 var normal := StyleBoxFlat.new()
 normal.bg_color = fill
 normal.set_corner_radius_all(10)
 normal.set_border_width_all(1)
 normal.border_color = border
 button.add_theme_stylebox_override("normal", normal)
 var hover := normal.duplicate() as StyleBoxFlat
 hover.bg_color = Color(minf(1.0, fill.r + 0.08), minf(1.0, fill.g + 0.14), minf(1.0, fill.b + 0.16), minf(1.0, fill.a + 0.05))
 hover.border_color = Color(minf(1.0, border.r + 0.12), minf(1.0, border.g + 0.12), minf(1.0, border.b + 0.12), 1.0)
 button.add_theme_stylebox_override("hover", hover)
 var pressed := normal.duplicate() as StyleBoxFlat
 pressed.bg_color = Color(minf(1.0, fill.r + 0.14), minf(1.0, fill.g + 0.24), minf(1.0, fill.b + 0.24), 0.94)
 button.add_theme_stylebox_override("pressed", pressed)
 var disabled := normal.duplicate() as StyleBoxFlat
 disabled.bg_color = Color(0.04, 0.10, 0.14, 0.55)
 disabled.border_color = Color(0.20, 0.30, 0.36, 0.60)
 button.add_theme_stylebox_override("disabled", disabled)
 button.add_theme_color_override("font_color", Color("eefaff"))
 button.add_theme_color_override("font_disabled_color", Color("668491"))

func _refresh_readout():
 if not is_instance_valid(readout_label):
  return
 var hud_view: String = str(control_prefs.get("hud_view", "tactical"))
 var state := flight_readout(home_transform)
 var mode_label := "DOCKED" if flight_mode==FlightMode.DOCKED else "FREE FLIGHT"
 var tutorial_tag := "   ·   TUTORIAL" if tutorial_limiter else ""
 var assist_tag := "   ·   ASSIST ON" if flight_assist else ""
 var auto_tag := "   ·   AUTO-DOCK" if auto_dock_active else ""
 if hud_view == "minimal":
  readout_label.visible = false
 elif hud_view == "tactical":
  readout_label.visible = true
  readout_label.add_theme_font_size_override("font_size", 16)
  readout_label.text = "%s%s%s%s" % [mode_label, tutorial_tag, assist_tag, auto_tag]
 else:
  readout_label.visible = true
  readout_label.add_theme_font_size_override("font_size", 18)
  var bearing := "%s%s%s   HOME %3.0f m   BEARING %+03.0f° / %+03.0f°" % [mode_label,tutorial_tag,assist_tag,float(state.home_distance_m),float(state.bearing_yaw_deg),float(state.bearing_pitch_deg)]
  var velocity := "RELATIVE VEL   %+05.1f  %+05.1f  %+05.1f m/s" % [float(state.relative_velocity.x),float(state.relative_velocity.y),float(state.relative_velocity.z)]
  var docking := "   DOCK READY" if bool(state.dock_ready) else ""
  readout_label.text = bearing+"\n"+velocity+docking
 if is_instance_valid(hud_button):
  hud_button.text = "HUD: " + ("TAC" if hud_view == "tactical" else ("CLS" if hud_view == "classic" else "MIN"))
 if is_instance_valid(auto_dock_button):
  var show_auto: bool = flight_mode == FlightMode.FREE and (can_auto_dock(home_transform) or auto_dock_active)
  auto_dock_button.visible = show_auto
  auto_dock_button.text = "CANCEL AUTO" if auto_dock_active else "AUTO-DOCK"
  if auto_dock_active:
   _set_button_style(auto_dock_button, Color("f49e38"), Color(0.28, 0.16, 0.05, 0.92))
  else:
   _set_button_style(auto_dock_button, Color("5ef2a8"), Color(0.06, 0.28, 0.20, 0.92))
 if is_instance_valid(launch_button):
  launch_button.visible = launch_enabled
  launch_button.disabled = not launch_enabled or flight_mode!=FlightMode.DOCKED
  if launch_enabled and flight_mode==FlightMode.DOCKED:
   _set_button_style(launch_button,Color("f49e38"),Color(0.26,0.16,0.06,0.88))
  else:
   _set_button_style(launch_button,Color("486978"),Color(0.05,0.13,0.18,0.62))
 if is_instance_valid(dock_button):
  dock_button.disabled = flight_mode!=FlightMode.FREE
  if bool(state.dock_ready):
   _set_button_style(dock_button,Color("5ef2a8"),Color(0.06,0.28,0.20,0.92))
  elif flight_mode==FlightMode.FREE:
   _set_button_style(dock_button,Color("68cad8"),Color(0.05,0.18,0.24,0.82))
  else:
   _set_button_style(dock_button,Color("486978"),Color(0.05,0.13,0.18,0.62))
 if is_instance_valid(assist_button):
  assist_button.text = "ASSIST ON" if flight_assist else "ASSIST"
  if flight_assist:
   _set_button_style(assist_button,Color("5ef2a8"),Color(0.06,0.26,0.20,0.90))
  else:
   _set_button_style(assist_button,Color("68cad8"),Color(0.05,0.18,0.24,0.82))

func _build_touch_controls():
 touch_layer = CanvasLayer.new()
 touch_layer.name = "FlightHUD"
 touch_layer.layer = 20
 add_child(touch_layer)
 touch_root = Control.new()
 touch_root.name = "FlightControls"
 touch_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 touch_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
 touch_layer.add_child(touch_root)
 hud_reticle = FlightReticle.new()
 hud_reticle.name = "FlightReticle"
 hud_reticle.ship = self
 touch_root.add_child(hud_reticle)
 readout_label = Label.new()
 readout_label.name = "FlightReadout"
 readout_label.position = Vector2(24,18)
 readout_label.size = Vector2(620,60)
 readout_label.add_theme_font_size_override("font_size",15)
 readout_label.add_theme_color_override("font_color",Color("d8f9ff"))
 readout_label.add_theme_constant_override("outline_size",5)
 touch_root.add_child(readout_label)
 _build_controls_panel()
 if not touch_enabled:
  return
 touch_root.mouse_filter = Control.MOUSE_FILTER_PASS
 translation_pad = FlightControlPad.new()
 translation_pad.name = "TranslationPad"
 translation_pad.label_text = "MOVE / THRUST"
 translation_pad.size = Vector2(188,188)
 touch_root.add_child(translation_pad)
 (translation_pad as FlightControlPad).axis_changed.connect(func(value: Vector2):
  touch_translation = Vector2(value.x,-value.y)
 )
 rotation_pad = FlightControlPad.new()
 rotation_pad.name = "RotationPad"
 rotation_pad.label_text = "LOOK / TURN"
 rotation_pad.size = Vector2(188,188)
 touch_root.add_child(rotation_pad)
 (rotation_pad as FlightControlPad).axis_changed.connect(func(value: Vector2):
  touch_rotation = Vector2(value.x,-value.y)
 )
 _add_hold_button("UP",Vector2.ZERO,Vector2(104,46),"up")
 _add_hold_button("DOWN",Vector2.ZERO,Vector2(104,46),"down")
 _add_hold_button("ROLL −",Vector2.ZERO,Vector2(98,46),"roll_left")
 _add_hold_button("ROLL +",Vector2.ZERO,Vector2(98,46),"roll_right")
 _add_hold_button("BOOST",Vector2.ZERO,Vector2(104,46),"boost")
 _add_hold_button("BRAKE",Vector2.ZERO,Vector2(104,44),"brake")
 fire_button = _make_button("FIRE",Vector2.ZERO,Vector2(180,50))
 fire_button.button_down.connect(_button_down.bind("fire",true))
 fire_button.button_up.connect(_button_down.bind("fire",false))
 _set_button_style(fire_button,Color("ff8243"),Color(0.32,0.11,0.06,0.88))
 controls_button = _make_button("SETTINGS",Vector2.ZERO,Vector2(96,44))
 controls_button.name = "CONTROLS"
 controls_button.pressed.connect(func(): toggle_controls_panel())
 hud_button = _make_button("HUD: TAC",Vector2.ZERO,Vector2(86,44))
 hud_button.name = "HUDVIEW"
 hud_button.pressed.connect(func(): cycle_hud_view())
 auto_dock_button = _make_button("AUTO-DOCK",Vector2.ZERO,Vector2(146,46))
 auto_dock_button.name = "AUTODOCK"
 auto_dock_button.visible = false
 auto_dock_button.pressed.connect(func(): toggle_auto_dock())
 course_button = _make_button("COURSE",Vector2.ZERO,Vector2(88,44))
 course_button.pressed.connect(request_course_toggle)
 assist_button = _make_button("ASSIST",Vector2.ZERO,Vector2(92,44))
 assist_button.pressed.connect(toggle_flight_assist)
 launch_button = _make_button("LAUNCH",Vector2.ZERO,Vector2(90,44))
 launch_button.pressed.connect(request_launch)
 dock_button = _make_button("DOCK",Vector2.ZERO,Vector2(80,44))
 dock_button.pressed.connect(request_dock)
 save_button = _make_button("SAVE FLIGHT",Vector2.ZERO,Vector2(106,44))
 save_button.pressed.connect(request_save)
 layout_editor = FlightLayoutEditor.new()
 layout_editor.name = "FlightLayoutEditor"
 layout_editor.ship = self
 touch_root.add_child(layout_editor)
 touch_root.move_child(controls_panel, touch_root.get_child_count() - 1)
 _layout_touch_controls()
 var vp := get_viewport()
 if vp and not vp.size_changed.is_connected(_layout_touch_controls):
  vp.size_changed.connect(_layout_touch_controls)

func _make_settings_card(parent: Node, title_text: String, border := Color("244c5c")) -> VBoxContainer:
 var card := PanelContainer.new()
 card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 var style := StyleBoxFlat.new()
 style.bg_color = Color(0.045, 0.125, 0.18, 0.92)
 style.border_color = border
 style.set_border_width_all(1)
 style.set_corner_radius_all(12)
 style.content_margin_left = 18
 style.content_margin_right = 18
 style.content_margin_top = 10
 style.content_margin_bottom = 11
 card.add_theme_stylebox_override("panel", style)
 var box := VBoxContainer.new()
 box.add_theme_constant_override("separation", 8)
 card.add_child(box)
 if not title_text.is_empty():
  var hdr := Label.new()
  hdr.text = title_text
  hdr.add_theme_font_size_override("font_size", 12)
  hdr.add_theme_color_override("font_color", Color("7ee6f5"))
  box.add_child(hdr)
 parent.add_child(card)
 return box

func _build_controls_panel():
 controls_panel = PanelContainer.new()
 controls_panel.name = "ControlsPanel"
 controls_panel.visible = false
 controls_panel.mouse_filter = Control.MOUSE_FILTER_STOP
 controls_panel.anchor_left = 0.5
 controls_panel.anchor_right = 0.5
 controls_panel.anchor_top = 0.5
 controls_panel.anchor_bottom = 0.5
 controls_panel.offset_left = -390
 controls_panel.offset_right = 390
 controls_panel.offset_top = -305
 controls_panel.offset_bottom = 305
 var bg := StyleBoxFlat.new()
 bg.bg_color = Color(0.025, 0.08, 0.125, 0.97)
 bg.border_color = Color("5fd9eb")
 bg.set_border_width_all(2)
 bg.set_corner_radius_all(16)
 bg.content_margin_left = 22
 bg.content_margin_right = 22
 bg.content_margin_top = 14
 bg.content_margin_bottom = 14
 controls_panel.add_theme_stylebox_override("panel", bg)

 var outer := VBoxContainer.new()
 outer.add_theme_constant_override("separation", 10)
 controls_panel.add_child(outer)

 # Header row
 var header := HBoxContainer.new()
 header.add_theme_constant_override("separation", 12)
 outer.add_child(header)
 var title := Label.new()
 title.text = "SHUTTLE SETTINGS"
 title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
 title.add_theme_font_size_override("font_size", 20)
 title.add_theme_color_override("font_color", Color("8ef0ff"))
 header.add_child(title)
 panel_mode_label = Label.new()
 panel_mode_label.name = "PanelModeLabel"
 panel_mode_label.text = "DOCKED"
 panel_mode_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
 panel_mode_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
 panel_mode_label.add_theme_font_size_override("font_size", 13)
 panel_mode_label.add_theme_color_override("font_color", Color("f4b04c"))
 header.add_child(panel_mode_label)
 var close_btn := Button.new()
 close_btn.text = "CLOSE"
 close_btn.custom_minimum_size = Vector2(104, 38)
 close_btn.focus_mode = Control.FOCUS_NONE
 close_btn.pressed.connect(func(): toggle_controls_panel(0))
 _set_button_style(close_btn, Color("5fd9eb"), Color(0.06, 0.20, 0.27, 0.90))
 header.add_child(close_btn)

 var divider := ColorRect.new()
 divider.custom_minimum_size = Vector2(0, 1)
 divider.color = Color("295363")
 outer.add_child(divider)

 # 3-tab navigation bar
 var tab_bar := HBoxContainer.new()
 tab_bar.add_theme_constant_override("separation", 10)
 outer.add_child(tab_bar)
 controls_tab_buttons.clear()
 controls_tab_pages.clear()
 for entry in [["handling", "Handling"], ["axes", "Axes"], ["hud", "HUD & Ship"]]:
  var tid := str(entry[0])
  var tbtn := Button.new()
  tbtn.name = "Tab_" + tid
  tbtn.text = str(entry[1])
  tbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
  tbtn.custom_minimum_size = Vector2(160, 40)
  tbtn.focus_mode = Control.FOCUS_NONE
  tbtn.pressed.connect(select_controls_tab.bind(tid))
  tab_bar.add_child(tbtn)
  controls_tab_buttons[tid] = tbtn

 # Body container holding all 3 tab pages
 var body := Control.new()
 body.size_flags_vertical = Control.SIZE_EXPAND_FILL
 body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 outer.add_child(body)

 # Page 1: Handling (Orientation Sensitivity & Damping + Propulsion & Stabilizer)
 var handling_page := VBoxContainer.new()
 handling_page.name = "Page_handling"
 handling_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 handling_page.add_theme_constant_override("separation", 10)
 body.add_child(handling_page)
 controls_tab_pages["handling"] = handling_page

 var orient_card := _make_settings_card(handling_page, "ORIENTATION  (PITCH / YAW / ROLL)")
 _add_scale_row(orient_card, "rotation_scale", "Turn Sensitivity", 0.20, 1.50, 0.10, Color("f4b04c"))
 _add_scale_row(orient_card, "rotation_damping", "Turn Damping", 0.00, 1.00, 0.10, Color("5fd9eb"))
 var orient_hint := Label.new()
 orient_hint.text = "Lower sensitivity softens stick response. Higher damping steadies spin on release (0% = free)."
 orient_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 orient_hint.add_theme_font_size_override("font_size", 12)
 orient_hint.add_theme_color_override("font_color", Color("96b8c4"))
 orient_card.add_child(orient_hint)

 var prop_card := _make_settings_card(handling_page, "PROPULSION & STABILIZER")
 _add_scale_row(prop_card, "thrust_scale", "Thrust Power", 0.50, 1.50, 0.10, Color("5ef2a8"))

 var prop_row := HBoxContainer.new()
 prop_row.add_theme_constant_override("separation", 10)
 prop_card.add_child(prop_row)
 var prop_lbl := Label.new()
 prop_lbl.text = "Propulsion Mode"
 prop_lbl.custom_minimum_size = Vector2(148, 38)
 prop_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
 prop_lbl.add_theme_font_size_override("font_size", 14)
 prop_row.add_child(prop_lbl)
 propulsion_mode_button = Button.new()
 propulsion_mode_button.name = "PropulsionModeButton"
 propulsion_mode_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 propulsion_mode_button.custom_minimum_size = Vector2(360, 38)
 propulsion_mode_button.focus_mode = Control.FOCUS_NONE
 propulsion_mode_button.pressed.connect(func(): cycle_propulsion_mode())
 prop_row.add_child(propulsion_mode_button)

 propulsion_desc_label = Label.new()
 propulsion_desc_label.text = ""
 propulsion_desc_label.add_theme_font_size_override("font_size", 12)
 propulsion_desc_label.add_theme_color_override("font_color", Color("96b8c4"))
 prop_card.add_child(propulsion_desc_label)

 var assist_row := HBoxContainer.new()
 assist_row.add_theme_constant_override("separation", 10)
 prop_card.add_child(assist_row)
 var assist_lbl := Label.new()
 assist_lbl.text = "Flight Assist"
 assist_lbl.custom_minimum_size = Vector2(148, 38)
 assist_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
 assist_lbl.add_theme_font_size_override("font_size", 14)
 assist_row.add_child(assist_lbl)
 assist_panel_button = Button.new()
 assist_panel_button.name = "FlightAssistButton"
 assist_panel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 assist_panel_button.custom_minimum_size = Vector2(360, 38)
 assist_panel_button.focus_mode = Control.FOCUS_NONE
 assist_panel_button.pressed.connect(func(): toggle_flight_assist())
 assist_row.add_child(assist_panel_button)

 # Page 2: Axes (Rotation & Thrust inversions side-by-side)
 var axes_page := VBoxContainer.new()
 axes_page.name = "Page_axes"
 axes_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 axes_page.add_theme_constant_override("separation", 12)
 axes_page.visible = false
 body.add_child(axes_page)
 controls_tab_pages["axes"] = axes_page

 var axes_cols := HBoxContainer.new()
 axes_cols.add_theme_constant_override("separation", 14)
 axes_cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
 axes_page.add_child(axes_cols)

 var rot_card := _make_settings_card(axes_cols, "ROTATION AXES", Color("66502b"))
 _add_toggle_row(rot_card, "invert_pitch", "Pitch")
 _add_toggle_row(rot_card, "invert_yaw", "Yaw")
 _add_toggle_row(rot_card, "invert_roll", "Roll")

 var thr_card := _make_settings_card(axes_cols, "THRUST AXES", Color("255d4a"))
 _add_toggle_row(thr_card, "invert_forward", "Forward / Back")
 _add_toggle_row(thr_card, "invert_strafe", "Strafe L / R")
 _add_toggle_row(thr_card, "invert_vertical", "Vertical U / D")

 var axes_hint := Label.new()
 axes_hint.text = "Axis inversions apply immediately to touch pads and keyboard flight inputs, and save automatically with checkpoints."
 axes_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
 axes_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 axes_hint.add_theme_font_size_override("font_size", 13)
 axes_hint.add_theme_color_override("font_color", Color("96b8c4"))
 axes_page.add_child(axes_hint)

 # Page 3: HUD & Ship (Layout, Coach, Emergency Recovery)
 var hud_page := VBoxContainer.new()
 hud_page.name = "Page_hud"
 hud_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 hud_page.add_theme_constant_override("separation", 14)
 hud_page.visible = false
 body.add_child(hud_page)
 controls_tab_pages["hud"] = hud_page

 var hud_card := _make_settings_card(hud_page, "COCKPIT HUD & COACH")
 var hud_row1 := HBoxContainer.new()
 hud_row1.add_theme_constant_override("separation", 12)
 hud_card.add_child(hud_row1)
 swap_pads_button = Button.new()
 swap_pads_button.text = "SWAP PADS  (Move ↔ Turn)"
 swap_pads_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 swap_pads_button.custom_minimum_size = Vector2(220, 44)
 swap_pads_button.focus_mode = Control.FOCUS_NONE
 swap_pads_button.pressed.connect(func(): swap_flight_pads())
 hud_row1.add_child(swap_pads_button)
 var arrange_btn := Button.new()
 arrange_btn.text = "ARRANGE & REASSIGN HUD"
 arrange_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 arrange_btn.custom_minimum_size = Vector2(220, 44)
 arrange_btn.focus_mode = Control.FOCUS_NONE
 arrange_btn.pressed.connect(enter_layout_edit)
 _set_button_style(arrange_btn, Color("5fd9eb"), Color(0.06, 0.22, 0.30, 0.92))
 hud_row1.add_child(arrange_btn)

 var hud_row2 := HBoxContainer.new()
 hud_row2.add_theme_constant_override("separation", 12)
 hud_card.add_child(hud_row2)
 var reset_layout_btn := Button.new()
 reset_layout_btn.text = "RESET HUD LAYOUT"
 reset_layout_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 reset_layout_btn.custom_minimum_size = Vector2(220, 44)
 reset_layout_btn.focus_mode = Control.FOCUS_NONE
 reset_layout_btn.pressed.connect(reset_layout)
 _set_button_style(reset_layout_btn, Color("68cad8"), Color(0.06, 0.19, 0.26, 0.88))
 hud_row2.add_child(reset_layout_btn)
 voice_coach_button = Button.new()
 voice_coach_button.text = "VOICE COACH: ON"
 voice_coach_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 voice_coach_button.custom_minimum_size = Vector2(220, 44)
 voice_coach_button.focus_mode = Control.FOCUS_NONE
 voice_coach_button.pressed.connect(func(): toggle_control_pref("voice_tutorial"))
 hud_row2.add_child(voice_coach_button)

 var rec_card := _make_settings_card(hud_page, "EMERGENCY SHIP RECOVERY", Color("b9772c"))
 var rec_note := Label.new()
 rec_note.text = "If the shuttle is wedged or far off course, tow it safely back to Bay 01 and clamp it into the dock."
 rec_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 rec_note.add_theme_font_size_override("font_size", 13)
 rec_note.add_theme_color_override("font_color", Color("d8c4a6"))
 rec_card.add_child(rec_note)
 var recover_btn := Button.new()
 recover_btn.name = "RecoverBayButton"
 recover_btn.text = "RECOVER TO BAY 01"
 recover_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 recover_btn.custom_minimum_size = Vector2(260, 44)
 recover_btn.focus_mode = Control.FOCUS_NONE
 recover_btn.pressed.connect(func():
  toggle_controls_panel(0)
  request_recover()
 )
 _set_button_style(recover_btn, Color("f49e38"), Color(0.26, 0.15, 0.05, 0.92))
 rec_card.add_child(recover_btn)

 # Persistent footer bar
 var footer := HBoxContainer.new()
 footer.add_theme_constant_override("separation", 14)
 outer.add_child(footer)
 var reset_btn := Button.new()
 reset_btn.text = "RESET DEFAULTS"
 reset_btn.custom_minimum_size = Vector2(180, 42)
 reset_btn.focus_mode = Control.FOCUS_NONE
 reset_btn.pressed.connect(reset_control_prefs)
 _set_button_style(reset_btn, Color("f49e38"), Color(0.20, 0.13, 0.06, 0.88))
 footer.add_child(reset_btn)
 var foot_note := Label.new()
 foot_note.text = "Changes save automatically"
 foot_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 foot_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
 foot_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
 foot_note.add_theme_font_size_override("font_size", 12)
 foot_note.add_theme_color_override("font_color", Color("80a7b5"))
 footer.add_child(foot_note)
 var done_btn := Button.new()
 done_btn.text = "DONE"
 done_btn.custom_minimum_size = Vector2(160, 42)
 done_btn.focus_mode = Control.FOCUS_NONE
 done_btn.pressed.connect(func(): toggle_controls_panel(0))
 _set_button_style(done_btn, Color("5ef2a8"), Color(0.06, 0.25, 0.18, 0.90))
 footer.add_child(done_btn)

 touch_root.add_child(controls_panel)
 _refresh_controls_panel()

func _add_toggle_row(parent: VBoxContainer, key: String, label_text: String):
 var row := HBoxContainer.new()
 row.add_theme_constant_override("separation", 8)
 var lbl := Label.new()
 lbl.text = label_text
 lbl.custom_minimum_size = Vector2(126, 40)
 lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
 lbl.add_theme_font_size_override("font_size", 14)
 row.add_child(lbl)
 var btn := Button.new()
 btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 btn.custom_minimum_size = Vector2(165, 40)
 btn.focus_mode = Control.FOCUS_NONE
 btn.pressed.connect(func(): toggle_control_pref(key))
 row.add_child(btn)
 parent.add_child(row)
 pref_buttons[key] = btn

func _add_scale_row(parent: VBoxContainer, key: String, label_text: String, lo: float, hi: float, step_btn: float, accent := Color("5fd9eb")):
 var row := HBoxContainer.new()
 row.add_theme_constant_override("separation", 8)
 var lbl := Label.new()
 lbl.text = label_text
 lbl.custom_minimum_size = Vector2(148, 36)
 lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
 lbl.add_theme_font_size_override("font_size", 14)
 row.add_child(lbl)
 var minus := Button.new()
 minus.text = "−"
 minus.custom_minimum_size = Vector2(40, 36)
 minus.focus_mode = Control.FOCUS_NONE
 minus.pressed.connect(func(): step_control_scale(key, -step_btn))
 _set_button_style(minus, Color("68cad8"), Color(0.05, 0.18, 0.24, 0.88))
 row.add_child(minus)
 var slider := FlightSettingSlider.new()
 slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 slider.set_range(lo, hi, 0.05, accent)
 slider.on_change = func(val: float, commit: bool):
  set_control_pref(key, val, commit)
 row.add_child(slider)
 scale_sliders[key] = slider
 var plus := Button.new()
 plus.text = "+"
 plus.custom_minimum_size = Vector2(40, 36)
 plus.focus_mode = Control.FOCUS_NONE
 plus.pressed.connect(func(): step_control_scale(key, step_btn))
 _set_button_style(plus, Color("68cad8"), Color(0.05, 0.18, 0.24, 0.88))
 row.add_child(plus)
 var val_lbl := Label.new()
 val_lbl.custom_minimum_size = Vector2(88, 36)
 val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
 val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
 val_lbl.add_theme_font_size_override("font_size", 14)
 val_lbl.add_theme_color_override("font_color", Color("d8f9ff"))
 row.add_child(val_lbl)
 parent.add_child(row)
 scale_labels[key] = val_lbl

func _refresh_controls_panel():
 if is_instance_valid(panel_mode_label):
  panel_mode_label.text = "DOCKED" if flight_mode == FlightMode.DOCKED else "FREE FLIGHT"
  panel_mode_label.add_theme_color_override("font_color", Color("f4b04c") if flight_mode == FlightMode.DOCKED else Color("5ef2a8"))
 for tid in controls_tab_pages:
  var pg: Control = controls_tab_pages[tid]
  if is_instance_valid(pg):
   pg.visible = (tid == controls_tab)
 for tid in controls_tab_buttons:
  var tb: Button = controls_tab_buttons[tid]
  if is_instance_valid(tb):
   if tid == controls_tab:
    _set_button_style(tb, Color("f4b04c"), Color(0.28, 0.18, 0.06, 0.94))
   else:
    _set_button_style(tb, Color("3c6b7a"), Color(0.05, 0.16, 0.22, 0.85))
 var labels := {
  "invert_pitch": ["Normal (Up = Nose Up)", "Inverted (Yoke)"],
  "invert_yaw": ["Normal (Right = Right)", "Inverted"],
  "invert_roll": ["Normal", "Inverted"],
  "invert_forward": ["Normal (Up = Fwd)", "Inverted"],
  "invert_strafe": ["Normal", "Inverted"],
  "invert_vertical": ["Normal", "Inverted"],
 }
 for key in pref_buttons:
  var btn: Button = pref_buttons[key]
  if not is_instance_valid(btn):
   continue
  var inv: bool = bool(control_prefs.get(key, false))
  var pair: Array = labels.get(key, ["Normal", "Inverted"])
  btn.text = str(pair[1] if inv else pair[0])
  if inv:
   _set_button_style(btn, Color("f49e38"), Color(0.28, 0.17, 0.06, 0.90))
  else:
   _set_button_style(btn, Color("68cad8"), Color(0.06, 0.20, 0.26, 0.86))
 for key in scale_labels:
  var lbl: Label = scale_labels[key]
  var v := float(control_prefs.get(key, 0.5 if key == "rotation_damping" else 1.0))
  if is_instance_valid(lbl):
   if key == "rotation_damping":
    lbl.text = "0% (Free)" if v < 0.01 else "%d%%" % roundi(v * 100.0)
   else:
    lbl.text = "%.2f×" % v
  var sl = scale_sliders.get(key)
  if sl != null and is_instance_valid(sl):
   sl.set_value_silent(v)
 if is_instance_valid(swap_pads_button):
  swap_pads_button.text = "SWAP PADS  (SWAPPED)" if swap_pads else "SWAP PADS  (Move ↔ Turn)"
  if swap_pads:
   _set_button_style(swap_pads_button, Color("5ef2a8"), Color(0.06, 0.26, 0.20, 0.90))
  else:
   _set_button_style(swap_pads_button, Color("f49e38"), Color(0.22, 0.14, 0.06, 0.88))
 if is_instance_valid(propulsion_mode_button):
  var pmode: String = str(control_prefs.get("propulsion_mode", "cruise"))
  if pmode == "cruise":
   propulsion_mode_button.text = "CRUISE COUPLED"
   _set_button_style(propulsion_mode_button, Color("5ef2a8"), Color(0.06, 0.26, 0.20, 0.90))
   if is_instance_valid(propulsion_desc_label):
    propulsion_desc_label.text = "Strafe & vertical auto-brake on release; forward/back coasts."
  elif pmode == "coupled":
   propulsion_mode_button.text = "FULL COUPLED"
   _set_button_style(propulsion_mode_button, Color("5fd9eb"), Color(0.06, 0.22, 0.30, 0.92))
   if is_instance_valid(propulsion_desc_label):
    propulsion_desc_label.text = "All three thrust axes automatically brake to a stop on release."
  else:
   propulsion_mode_button.text = "NEWTONIAN"
   _set_button_style(propulsion_mode_button, Color("f49e38"), Color(0.24, 0.15, 0.06, 0.88))
   if is_instance_valid(propulsion_desc_label):
    propulsion_desc_label.text = "Pure 6-DOF inertia with no automatic translational braking."
 if is_instance_valid(assist_panel_button):
  assist_panel_button.text = "ON  (Min 70% Stabilizer)" if flight_assist else "OFF  (Uses Turn Damping)"
  if flight_assist:
   _set_button_style(assist_panel_button, Color("5ef2a8"), Color(0.06, 0.26, 0.20, 0.90))
  else:
   _set_button_style(assist_panel_button, Color("68cad8"), Color(0.06, 0.20, 0.26, 0.86))
 if is_instance_valid(voice_coach_button):
  var vt_on := bool(control_prefs.get("voice_tutorial", true))
  voice_coach_button.text = "VOICE COACH: ON" if vt_on else "VOICE COACH: TEXT ONLY"
  if vt_on:
   _set_button_style(voice_coach_button, Color("5ef2a8"), Color(0.06, 0.26, 0.20, 0.90))
  else:
   _set_button_style(voice_coach_button, Color("f49e38"), Color(0.24, 0.15, 0.06, 0.88))

func _layout_touch_controls():
 if not touch_enabled or not is_instance_valid(touch_root):
  return
 var s := _view_size()
 var defaults := _default_control_positions(s)
 for cname in defaults:
  var ctrl := touch_root.get_node_or_null(cname) as Control
  if ctrl == null:
   continue
  if control_layout.has(cname):
   var norm: Vector2 = control_layout[cname]
   var center := clamp_control_center(ctrl, Vector2(norm.x * s.x, norm.y * s.y), s)
   ctrl.position = center - ctrl.size * 0.5
  else:
   ctrl.position = defaults[cname]

func _make_button(text_value: String, at: Vector2, dimensions: Vector2) -> Button:
 var button := Button.new()
 button.name = text_value.replace(" ","")
 button.text = text_value
 button.position = at
 button.size = dimensions
 button.focus_mode = Control.FOCUS_NONE
 button.add_theme_font_size_override("font_size",14)
 var normal := StyleBoxFlat.new()
 normal.bg_color = Color(0.05,0.18,0.24,0.82)
 normal.set_corner_radius_all(12)
 normal.set_border_width_all(1)
 normal.border_color = Color("68cad8")
 button.add_theme_stylebox_override("normal",normal)
 var pressed := normal.duplicate() as StyleBoxFlat
 pressed.bg_color = Color(0.18,0.5,0.58,0.9)
 button.add_theme_stylebox_override("pressed",pressed)
 touch_root.add_child(button)
 return button

func _add_hold_button(label: String, at: Vector2, dimensions: Vector2, action: String):
 var button := _make_button(label,at,dimensions)
 button.button_down.connect(_button_down.bind(action,true))
 button.button_up.connect(_button_down.bind(action,false))
