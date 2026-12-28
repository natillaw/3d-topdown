extends "res://tools/warrior_sheet.gd"
## Hojas de contacto de los clips del mago, con su bastón. Mismas opciones que warrior_sheet.gd (sin estelas).
## CAPTURE_DIR=... tools/godot.sh 60 --path . --position 12000,12000 --audio-driver Dummy --max-fps 60 res://tools/mage_sheet.tscn -- mag_nova


func _figure() -> LowpolyCharacter:
	var figure := super()
	var hand := figure.skeleton.find_child("Hand_r", false, false)
	var staff := (load("res://assets/models/lowpoly/staff.glb") as PackedScene).instantiate() as Node3D
	var old := hand.get_child(0) as Node3D
	staff.transform = old.transform
	old.free()
	hand.add_child(staff)
	return figure


func _trail(_index: int, _path: String, _time: float, _info: Dictionary) -> void:
	pass
