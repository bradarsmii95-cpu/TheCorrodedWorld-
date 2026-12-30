extends Node3D
## Runtime container for one 200 x 200 meter world region.
## Geometry/content is attached beneath this node; persistent state is stored by region ID.

var region_coordinate: Vector2i = Vector2i.ZERO
var district_coordinate: Vector2i = Vector2i.ZERO
var region_id: String = ""
var district_id: String = ""
var is_city: bool = true
var world_seed: int = 0

func configure(region: Vector2i, seed_value: int) -> void:
	region_coordinate = region
	is_city = WorldLayout.is_city_region(region)
	district_coordinate = WorldLayout.district_from_region(region) if is_city else Vector2i(-1, -1)
	region_id = WorldLayout.stable_region_id(region)
	district_id = WorldLayout.stable_district_id(district_coordinate) if is_city else "periphery"
	world_seed = hash("%d:%d:%d" % [seed_value, region.x, region.y])
	position = WorldLayout.region_origin(region)
