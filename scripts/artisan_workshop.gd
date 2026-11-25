class_name ArtisanWorkshop
extends StaticBody3D
## The shed's solid footprint and the future artisan's work position.

@onready var bench: ArtisanBench = $ToolBench
@onready var artisan_worker_slot: Marker3D = $ArtisanWorkerSlot

var _footprint: WorkerFootprint


func _ready() -> void:
	_footprint = WorkerFootprint.new(self, $Footprint)


func open() -> void:
	bench.open()


func worker_detour(from: Vector3, to: Vector3) -> Array[Vector3]:
	return _footprint.around(from, to)
