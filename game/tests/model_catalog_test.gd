extends "res://tests/lab_test.gd"
const Settings = preload("res://api_settings.gd")

func run():
 Settings.loaded = true
 lab = load("res://atrium.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 await ticks(5)
 tap(KEY_ESCAPE)
 await ticks(3)
 var ui = lab.api_settings
 check(ui.launcher.visible,"Mac Settings button")
 tap(KEY_F2)
 lab.terminal.provider()
 await ticks(3)
 check(ui.visible and paused,"Settings opens")
 for provider in 2:
  ui.select(provider)
  ui.browse()
  while ui.fetch:
   await process_frame
  print("Catalog ",provider," ",ui.models[provider].size()," ",ui.model_label.text," ",ui.model_price.text)
  check(ui.models[provider].size()>0 and "1M tokens" in ui.model_price.text,"Rates loaded")
  ui.filter_models("gpt-4o-mini")
  check(ui.results.item_count>0,"Filter")
  ui.chooser.hide()
 ui.close()
 print("CATALOG failures ",failures)
 await finish_test(int(failures>0))
