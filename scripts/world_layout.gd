class_name WorldLayout
extends RefCounted
## Pure coordinate rules for the persistent world grid.
## The unique city is 100 x 100 regions: 20 x 20 districts, each 5 x 5 blocks.
## One block/streaming region is 200 x 200 meters. The city spans -10 km..+10 km.

const WorldScale = preload("res://scripts/world_scale.gd")
const CITY_START_REGION := Vector2i(50, 50)
const RESIDENTIAL_TOWER_REGION := Vector2i(51, 50)
const PLATFORM_TOP_Y: float = 0.0

static func region_from_world(position: Vector3) -> Vector2i:
	var half_width := WorldScale.MAP_WIDTH_METERS * 0.5
	var half_depth := WorldScale.MAP_DEPTH_METERS * 0.5
	return Vector2i(
		floori((position.x + half_width) / WorldScale.REGION_SIZE_METERS),
		floori((position.z + half_depth) / WorldScale.REGION_SIZE_METERS)
	)

static func is_city_region(region: Vector2i) -> bool:
	return (
		region.x >= 0 and region.x < WorldScale.MAP_REGIONS_PER_AXIS
		and region.y >= 0 and region.y < WorldScale.MAP_REGIONS_PER_AXIS
	)

static func district_from_region(region: Vector2i) -> Vector2i:
	return Vector2i(
		floori(float(region.x) / WorldScale.REGIONS_PER_DISTRICT),
		floori(float(region.y) / WorldScale.REGIONS_PER_DISTRICT)
	)

static func region_origin(region: Vector2i) -> Vector3:
	var half_width := WorldScale.MAP_WIDTH_METERS * 0.5
	var half_depth := WorldScale.MAP_DEPTH_METERS * 0.5
	var half_region := WorldScale.REGION_SIZE_METERS * 0.5
	return Vector3(
		region.x * WorldScale.REGION_SIZE_METERS - half_width + half_region,
		0.0,
		region.y * WorldScale.REGION_SIZE_METERS - half_depth + half_region
	)

static func stable_region_id(region: Vector2i) -> String:
	return "region_%d_%d" % [region.x, region.y]

static func stable_district_id(district: Vector2i) -> String:
	return "district_%02d_%02d" % [district.x, district.y]

static func stable_block_id(region: Vector2i) -> String:
	return stable_region_id(region)
