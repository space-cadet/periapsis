extends SceneTree
const Vault = preload("res://api_settings.gd")

func _initialize():
 var slot := "test-"+str(Time.get_ticks_usec())
 var value := "dummy-token-"+slot
 var saved := Vault.vault("save",slot,value)=="OK"
 var restored := Vault.vault("read",slot)==value
 var removed := Vault.vault("remove",slot)=="OK" and Vault.vault("read",slot)==""
 print("Vault save/read/remove ",[saved, restored, removed])
 quit(0 if saved and restored and removed else 1)
