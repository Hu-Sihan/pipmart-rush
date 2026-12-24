extends Node3D

@export var tail_angle := 1.36
@export var tyre_radius := 0.21
@export var parcel_level := 0.67

func pose(tail: float, door: float, distance: float, loaded: int) -> void:
	$Visual/PMTrunk.rotation.x = tail * tail_angle
	$Visual/PMDriver.rotation.y = door * 1.17
	for wheel in [$Visual/PMWheel1,$Visual/PMWheel2,$Visual/PMWheel3,$Visual/PMWheel4]:
		wheel.rotation.x = -distance/tyre_radius
	for i in $Parcels.get_child_count():
		var bag: Node3D = $Parcels.get_child(i)
		bag.visible = loaded > i
		bag.position.y = parcel_level
