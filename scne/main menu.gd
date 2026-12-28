extends Node2D

var door = false
func _ready():
	Global.life = 100
func _process(delta):
	if door == true:
		if Input.is_action_just_pressed("accept"):
			get_tree().change_scene_to_file("res://scne/main_map.tscn")
func _on_area_2d_area_shape_entered(area_rid, area, area_shape_index, local_shape_index):
	door = true


func _on_area_2d_area_shape_exited(area_rid, area, area_shape_index, local_shape_index):
	door = false
