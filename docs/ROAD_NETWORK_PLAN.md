# Road Network Plan — The Corroded World

## Goal

Replace the current collection of independent straight road strips with a coherent metropolitan road network. The city must read as a real, planned 20 × 20 km metropolis: a hierarchy of streets, continuous curved boulevards, ring roads, radial routes, and a small number of legible grade-separated interchanges. Intersections must preserve lane/road width and connect through actual road geometry, not circular patches placed over overlapping rectangles.

## 1. City-wide structure

The network is organized in five complementary layers:

1. **Local street grid** — the default fabric inside districts. Mostly orthogonal, but not mathematically endless: blocks are grouped into neighborhoods and local streets can bend or terminate at major corridors. Use the existing district spacing as a starting point, not as an immutable rule.
2. **Collector avenues** — wider streets that gather local traffic and connect neighborhood centers. They should form a legible hierarchy and avoid changing width abruptly at district boundaries.
3. **Primary radial boulevards** — eight major corridors from the central city toward the outer districts. They are broad, visually prominent, and may use gentle curves to avoid a rigid wheel-and-spoke appearance.
4. **Ring boulevards** — continuous curved routes around the center, connecting radial corridors and distributing traffic between districts. Their geometry must be generated from global coordinates so streamed region boundaries do not create gaps.
5. **Expressways and interchanges** — selected radial/ring crossings become grade-separated junctions. Use ramps with large-radius curves, merge/diverge tapers, and bridges/underpasses. Do not make every crossing an interchange; reserve them for a few major corridors so the city remains believable.

## 2. Road hierarchy and target dimensions

| Class | Typical paved width | Intended use |
| --- | ---: | --- |
| Local street | 6–8 m | Access to blocks and buildings |
| Collector | 12–19 m | Neighborhood circulation |
| Urban arterial | 24–28 m | Main cross-city movement |
| Ring / radial boulevard | 28–34 m | Major city connections |
| Expressway carriageway | 10–12 m each direction | Grade-separated high-capacity routes |
| Ramp | 7–9 m | Interchange connectors |

Widths are properties of a road segment, not values inferred from arbitrary loop indexes. A road must retain its width through a junction unless a designed taper explicitly changes it.

## 3. Geometry model

### 3.1 Road descriptors

Represent each road as a stable descriptor in world coordinates:
- unique ID and class;
- centerline as a sequence of points or analytic curve segments;
- paved width and optional lane/shoulder metadata;
- elevation profile;
- surface material;
- junction/connection metadata.

The descriptor is independent of the currently loaded 200 m region. Regions only request the portions of descriptors that intersect their bounds.

### 3.2 Curved road mesh

Build road surfaces as ribbon meshes along sampled centerlines:
- sample curves by maximum segment length and curvature error, not by a fixed coarse polygon count;
- calculate left/right edges from smoothed tangents;
- use consistent winding and normals;
- clip or split triangles against region bounds while retaining a small shared overlap to prevent hairline gaps;
- use the same global sampling and deterministic IDs in every region.

Straight roads are the special case of a two-point centerline. Ring roads, bends, ramps, and curved boulevards use the same mesh path. This avoids the current mismatch where straight roads are boxes and curves are many unrelated boxes.

### 3.3 Junctions

At-grade intersections are built as one connected surface:
- find centerline intersections in global coordinates;
- trim incoming road ribbons to their junction boundary;
- construct a junction polygon from the actual incoming road edges;
- round corners with tangent-continuous arcs whose radius is appropriate to the road class;
- triangulate the resulting polygon and connect it to the trimmed road edges;
- preserve the full approach width and lane alignment.

Do not add circular pads. Do not leave the original square road ends underneath a rounded overlay. Do not allow two unrelated road meshes to fight for the same surface.

### 3.4 Grade separation

A grade-separated crossing has distinct elevation layers:
- the priority expressway remains continuous and receives a smooth vertical profile over/under the crossing;
- the crossing road remains at its own level;
- ramps use cubic Bézier or clothoid-like transition curves in plan view and smooth elevation profiles;
- ramps connect to the correct carriageway with merge/diverge tapers;
- bridge decks, supports, parapets, and collision are separate from the road surface;
- minimum vertical clearance and maximum grade are explicit parameters.

A visual crossing without elevation separation is not an interchange.

## 4. Interchange placement

Use a limited, deliberate set of interchange nodes:
- central orbital / radial junctions: major directional connections;
- one or two outer ring intersections: expressway access between districts;
- selected peripheral connections: highway exits toward the edge of the city.

Each interchange should have a distinct, readable layout selected from a small kit:
- trumpet for a terminating highway;
- directional or semi-directional ramps for high-volume radial/ring movements;
- compact diamond for a local arterial crossing an expressway;
- cloverleaf only where space permits and where weaving can be avoided.

Avoid placing an interchange at every grid crossing. The local grid should connect to the arterial network through ordinary junctions and occasional ramps.

## 5. District and block layout

The current concentric bands remain a useful city-planning backbone, but the street layout should gain variation:
- central districts: tighter blocks, more frequent collectors, curved civic boulevards and plazas only where they are genuine urban spaces;
- middle districts: mixed grid and diagonal connectors, larger blocks near major corridors;
- outer districts: wider spacing, industrial/service roads, highway access and irregular perimeter connections;
- major parks, rail corridors, rivers, industrial compounds, and large civic sites can interrupt the grid and create realistic bends or cul-de-sacs.

Do not introduce random curvature per region. Curves and network decisions must be global and deterministic so neighboring streamed regions agree.

## 6. Streaming and performance constraints

- The road plan is generated from global city coordinates, never from a region-local random seed.
- Every road and junction has a stable ID.
- A region builds only descriptors whose bounds intersect its expanded region bounds.
- Geometry crossing a region edge must be split deterministically; both neighboring regions must calculate matching edge vertices.
- Avoid scanning every road in the entire 20 km city for every region. Use spatial buckets by district or road bounding box.
- Batch mesh surfaces by road class/material where practical. Do not create hundreds of independent nodes for tiny curve segments.
- Keep road mesh generation separate from building generation and region save-state logic.

## 7. Implementation sequence

1. **Network data model** — define road descriptors, curve sampling, stable IDs, and spatial lookup.
2. **Ribbon mesh builder** — replace box-per-road rendering for straight and curved centerlines; validate region-edge continuity.
3. **Primary curved network** — build continuous ring roads and gently curved radial boulevards.
4. **At-grade junctions** — replace overlapping plus-shaped strips with trimmed ribbons and rounded junction polygons.
5. **Expressway corridors** — add selected elevated/depressed segments with explicit vertical profiles.
6. **Interchange kit** — implement one tested interchange layout at a time, beginning with a diamond and then a directional/ring-radial layout.
7. **Secondary/local network** — reconnect collectors and local streets to the new primary network.
8. **Validation** — run Godot headless import/smoke checks, inspect generated geometry at district and region boundaries, and verify no width discontinuities, gaps, z-fighting, or unconnected ramps.

## 8. Acceptance criteria

- The city has a recognizable hierarchy rather than a uniform mesh of straight strips.
- At least the primary ring roads and selected boulevard/ramp routes are genuinely curved.
- Road width is continuous through ordinary junctions and changes only through intentional tapers.
- Rounded junctions are real connected geometry, not circular overlays.
- At least one complete grade-separated interchange has separated elevations, connected ramps, and no at-grade collision.
- Neighboring 200 m regions produce seamless road edges and matching curve samples.
- The system remains deterministic and does not create a large per-frame or per-region search cost.
- The existing city floor, region streaming, and unrelated world systems remain intact.
