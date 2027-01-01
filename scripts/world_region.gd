extends Node3D
## Runtime container for one 200 x 200 meter world region.
## Geometry/content is attached beneath this node; persistent state is stored by region ID.

const RegionStateStore = preload("res://scripts/region_state_store.gd")
const RoadNetwork = preload("res://scripts/road_network.gd")
const ResidentialTower = preload("res://scripts/residential_tower.gd")
const CityDistrictBuilder = preload("res://scripts/city_district_builder.gd")

var region_coordinate: Vector2i = Vector2i.ZERO
var district_coordinate: Vector2i = Vector2i.ZERO
var region_id: String = ""
var district_id: String = ""
var is_city: bool = true
var world_seed: int = 0
var region_state: Dictionary = {}

func configure(region: Vector2i, seed_value: int) -> void:
	region_coordinate = region
	is_city = WorldLayout.is_city_region(region)
	district_coordinate = WorldLayout.district_from_region(region) if is_city else Vector2i(-1, -1)
	region_id = WorldLayout.stable_region_id(region)
	district_id = WorldLayout.stable_district_id(district_coordinate) if is_city else "periphery"
	world_seed = hash("%d:%d:%d" % [seed_value, region.x, region.y])
	region_state = RegionStateStore.load_region(region_id)
	position = WorldLayout.region_origin(region)

func save_region_state() -> bool:
	if region_id.is_empty():
		push_warning("WorldRegion: cannot save before configure().")
		return false
	return RegionStateStore.save_region(region_id, region_state)

func _ready() -> void:
	RoadNetwork.build(self, region_coordinate)
	if is_city:
		CityDistrictBuilder.build(self, region_coordinate, world_seed)
	if region_coordinate == WorldLayout.RESIDENTIAL_TOWER_REGION:
		var tower := Node3D.new()
		tower.name = "ResidentialTower16F"
		# Put the tower in the clear block east of spawn, away from radial roads.
		tower.position = Vector3.ZERO
		tower.rotation.y = PI * 0.5
		tower.set_script(ResidentialTower)
		add_child(tower)
