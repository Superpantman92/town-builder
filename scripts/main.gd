extends Node3D

@onready var island: MeshInstance3D = $Island
@onready var ground: StaticBody3D = $Ground
@onready var ground_shape: CollisionShape3D = $Ground/CollisionShape3D


func _ready() -> void:
	ground.transform = island.transform
	ground_shape.shape = island.mesh.create_trimesh_shape()
