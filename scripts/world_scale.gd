extends RefCounted
## Единая метрическая система мира.
## 1 Godot unit = 1 метр. Все размеры геометрии и координаты задаются в метрах.

const METERS_PER_UNIT: float = 1.0
const UNITS_PER_METER: float = 1.0

## Целевые габариты полной городской карты: 20 × 20 км (400 км²).
const MAP_WIDTH_METERS: float = 20000.0
const MAP_DEPTH_METERS: float = 20000.0
const MAP_AREA_SQUARE_KM: float = 400.0

static func meters_to_units(meters: float) -> float:
	return meters * UNITS_PER_METER

static func units_to_meters(units: float) -> float:
	return units * METERS_PER_UNIT

static func kilometers_to_meters(kilometers: float) -> float:
	return kilometers * 1000.0
