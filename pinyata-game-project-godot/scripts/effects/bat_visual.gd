extends Node3D

func _ready() -> void:
	var shapes := preload("res://ToyShapes.gd").new()
	shapes.oval(self,Vector3.ZERO,Vector3(0.29,0.17,0.29),"ffb741")
	shapes.tube(self,Vector3.UP*0.35,0.70,0.115,0.12,"503b64")
	for i in range(4):
		shapes.tube(self,Vector3.UP*(0.12+i*0.14),0.05,0.123,0.123,"ec6685")
	shapes.tube(self,Vector3.UP*1.10,0.86,0.12,0.25,"efaf59")
	shapes.tube(self,Vector3.UP*1.84,0.66,0.25,0.285,"ffcf80")
	shapes.tube(self,Vector3.UP*1.86,0.12,0.275,0.275,"e75867")
	shapes.oval(self,Vector3.UP*2.16,Vector3(0.57,0.26,0.57),"ffcf80")
