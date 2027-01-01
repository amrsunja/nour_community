# Quiz History map format (v1)

The Quiz History map is drawn natively by the app (no images). Supabase tells the client **what** to draw and **where** with small JSON scenes made of keywords. Each keyword is a vector art (tree, rock, village, ark…) compiled into the app from an SVG.

- `qh_chapters.map`: the scene of one chapter (one "tile" of the map).
- `qh_universes.map`: universe-wide parts, such as the night sky above the last chapter.
- `qh_universes.theme`: how the universe looks in the universes list.

Content is loaded with `backend/supabase/tools/quiz_history_import.py` (see "Loading content" below).

## Coordinates

- Every scene is designed for a screen **393 units wide** (the Figma frame). The app scales it to the device width.
- `x` and `y` are the **top-left** corner of an art box, with `y` going **down from the top of the tile**.
- The map is drawn bottom-up, Duolingo style: chapter 1 sits at the bottom and the road climbs. Inside a tile the art stays upright, so lay out each tile as it appears on screen: the road enters at the bottom of the tile and leaves at the top.
- `h` of a tile is its height in design units. The Figma chapter frames are 1179 units tall.

## Chapter scene

```json
{
  "v": 1,
  "h": 1179,
  "bg": "#87936B",
  "layers": [
    {"k": "patch", "x": 20, "y": 300, "w": 140},
    {"k": "tree", "x": 24, "y": 470, "w": 97, "a": "sway"},
    {"k": "tree", "x": 290, "y": 640, "w": 80, "flip": true, "a": "sway"},
    {"k": "waterfall", "x": 250, "y": 60, "w": 90, "a": "flow"},
    {"k": "ruins_arch", "x": 150, "y": 1021, "w": 110, "z": 1}
  ],
  "path": [[207, 1179], [207, 1084], [120, 950], [260, 780], [196, 0]],
  "pads": [[207, 1040], [140, 930], [230, 820]]
}
```

| Key | Required | Meaning |
|---|---|---|
| `v` | yes | Format version. Always `1` for now. |
| `h` | no | Tile height in design units (default 1179). |
| `bg` | no | Ground colour `#RRGGBB` (default `#87936B`). |
| `layers` | no | Props, drawn in order (first = furthest back). |
| `path` | no | Centre line of the road, **in play order** (level 1 first), so usually from the bottom of the tile up. The app smooths it (Catmull-Rom). |
| `pads` | no | Centre of each level, in play order. |

When a chapter has more levels than `pads`, the app spreads the missing ones evenly along the road after the last pad. With no `pads` at all, every level is placed on the road. In the last chapter of a universe, the road is cut right after the last level.

### Layer keys

| Key | Required | Meaning |
|---|---|---|
| `k` | yes | Art keyword: the SVG file name in `nour_app/tool/quiz_map/svg/`. |
| `x`, `y` | yes | Top-left corner of the art, in design units. |
| `w` | yes | Width in design units. |
| `h` | no | Height. Defaults to `w` divided by the art's aspect ratio, which keeps its proportions. |
| `flip` | no | `true` mirrors the art horizontally. |
| `o` | no | Opacity, from 0 to 1. |
| `a` | no | Animation: `sway`, `bob`, `flow`, `twinkle`, `pulse` or `drift` (see below). |
| `z` | no | `1` draws the prop **above** the road, for example a gate the road goes through. |

### Animations

| `a` | Effect | Good for |
|---|---|---|
| `sway` | Gentle rotation around the base. | Trees, palms, grass. |
| `bob` | Floats up and down. | Boats, the ark on water. |
| `flow` | Light bands run down the art. | Rivers, waterfalls. |
| `twinkle` | Fades and scales. | Stars, sparkles. |
| `pulse` | Slow breathing. | The moon, glowing objects. |
| `drift` | Small horizontal drift. | Ripples, small clouds. |

All animations share one clock. Props that don't move are rasterized once, so a busy tile costs almost nothing.

### Forward compatibility

An app that doesn't know a keyword, an animation or a key **skips it** without errors. New arts can therefore be added to the content as soon as the app version that ships them is released. Older apps simply don't draw them.

## Universe scene (`qh_universes.map`)

```json
{
  "v": 1,
  "top": {"h": 190, "bg": "#272E22", "layers": [
    {"k": "hills_back", "x": -20, "y": 120, "w": 230},
    {"k": "sparkle", "x": 60, "y": 30, "w": 10, "a": "twinkle"},
    {"k": "moon", "x": 300, "y": 24, "w": 46, "a": "pulse"}
  ]}
}
```

- `top` is drawn above the last chapter: the sky the intro scroll starts from.
- `bottom`, which is optional, would be drawn below chapter 1. It isn't used yet.

Both are scenes in the same format as a chapter, usually without `path` or `pads`.

## Universe theme (`qh_universes.theme`)

```json
{"island": ["mountains_snow", "ruins_arch", "tree", "waterfall", "ark_on_water", "sea_parted"], "sky": "#272E22", "ground": "#87936B"}
```

`island` lists up to 6 art keywords, placed back to front on the floating island of the universes list. Water arts (`ark_on_water`, `sea_parted`) don't take one of those slots: up to 2 of them sit in lagoons on the island's front rim (front left, then front right), their water spilling over the edge.

## Adding an art

1. In Figma, select the element (for example the village of chapter 2) and export it as SVG.
2. Save the file as `nour_app/tool/quiz_map/svg/<keyword>.svg`, with a snake_case keyword such as `village.svg`.
3. Run `make gen-map-arts` in `nour_app/`. This regenerates `lib/src/core/design_system/src/components/quiz_map/ui_map_arts.dart`, which contains:
   - one `UIMapArt` per keyword, built from native `Path` calls;
   - the keyword registry `UIMapArts.byKey`;
   - a widget `UIMap<Keyword>` per art, for use anywhere in the app.
4. Use the keyword in the chapter JSON.

Supported SVG features:

- elements: path, rect, circle, ellipse, polygon, polyline, line and groups;
- fill and stroke colours with opacity;
- fill-rule, transforms, and linear and radial gradients.

Masks, filters and clip paths are ignored, and the generator prints a warning when it skips one.

## Loading content

```bash
python3 backend/supabase/tools/quiz_history_import.py backend/supabase/seeds/quiz_history/prophets -o /tmp/prophets.sql
```

The folder holds:

- `universe.json`
- `maps/*.json`
- `levels.csv` and `questions.csv`, or a `content.xlsx` file with the sheets `levels` and `questions`.

The importer:

- validates everything;
- warns about keywords the app doesn't know;
- writes one transaction of upserts on natural keys (universe id, chapter number, level number, question position);
- deactivates questions that are no longer in the import.

Run the generated SQL in the Supabase SQL editor, or with `psql`.

Levels without active questions are skipped by the game, so content can be loaded chapter by chapter.

## Game rules (server-side, `app_config`)

| Key | Default | Meaning |
|---|---|---|
| `quiz_history_enabled` | `true` | Kill switch. When off, the nav bar shows Dhikr again. |
| `quiz_history_free_levels` | `3` | Levels playable without Premium. |
| `quiz_history_preview_levels` | `3` | Premium levels shown, greyed out, after the free ones. |
| `quiz_history_reveal_ahead` | `3` | Levels out of the clouds from the current one. |
| `quiz_history_pass_percent` | `60` | Default pass score, in % of the level's max Ajr, used when `qh_levels.pass_ajr` is null. |
| `quiz_history_energy_max` | `3` | Energy cap, for Premium users too. |
| `quiz_history_energy_refill_minutes` | `120` | Minutes to refill 1 energy point. |
