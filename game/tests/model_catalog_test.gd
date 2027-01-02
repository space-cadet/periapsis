extends "res://tests/lab_test.gd"
const Settings = preload("res://api_settings.gd")

func run():
 if "--touch" in OS.get_cmdline_user_args():
  push_error("model_catalog requires desktop controls")
  await finish_test(2)
  return
 var catalog = preload("res://model_catalog.gd")
 check(catalog.parse(1, {"openai":null}).is_empty(),"Ignore malformed provider")
 check(catalog.parse(0, {"data":[{"id":"bad","architecture":null}]}).is_empty(),"Ignore malformed modalities")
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
  if "--fixture-catalog" not in OS.get_cmdline_user_args():
   ui.browse()
   while ui.fetch:
    await process_frame
  else:
   # Both public services use different shapes and units. Exercise the same
   # response handler without making regression runs depend on pricing updates.
   var id: String = Settings.MODELS[provider]
   var payload := {"data":[{"id":id,"pricing":{"prompt":"0.000002","completion":"0.000004"}}]}
   if provider == 1:
    payload = {"openai":{"models":{id:{"id":id,"cost":{"input":2,"output":4}}}}}
   ui.fetch = HTTPRequest.new()
   ui.add_child(ui.fetch)
   ui.receive(HTTPRequest.RESULT_SUCCESS,200,[],JSON.stringify(payload).to_utf8_buffer(),provider)
   check(ui.model_price.text=="$2.0 in   /   $4.0 out   /   1M tokens","Equivalent provider rates")
  print("Catalog ",provider," ",ui.models[provider].size()," ",ui.model_label.text," ",ui.model_price.text)
  check(ui.models[provider].size()>0 and "1M tokens" in ui.model_price.text,"Rates loaded")
  ui.filter_models(Settings.MODELS[provider])
  check(ui.results.item_count>0,"Filter")
  ui.chooser.hide()
 ui.close()
 print("CATALOG failures ",failures)
 await finish_test(int(failures>0))
