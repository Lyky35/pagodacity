# 🌆 Neon Pagoda City

A huge, living, procedurally generated cyberpunk megacity with a neon-lit pagoda heart — built as **one self-contained `index.html`** (no build step, no assets, Three.js from CDN).

![neon pagoda city](https://img.shields.io/badge/three-0.186.1-blue) ![seeded](https://img.shields.io/badge/seed-deterministic-orange)

## What it is

- A 640 × 640 voxel island with a firewall-ringed megacity: 13-tier grand shrine-spire, corpo palace, shrine hill with a 5-tower cluster, Arasaka-class corporate tower, dockyard, a mountain path of glowing torii gates, and five mega-spires.
- Everything is generated from a seed: terrain → channel & canals → firewall → street plan → districts → landmarks → cyber-tenements → skyway bridges → neon → bioluminescent flora → hydroponic farms → meshing → traffic & life.
- Same seed, same city, on every machine. Share a city as a link: `index.html?seed=12345`.
- Chunked face meshing with per-vertex ambient occlusion, night-first day/night cycle, heavy bloom, glowing neon palette, instanced flying cars on lane networks, patrol drones, rain, citizens with glowing visors, cargo barges, bio-koi, holo lanterns, data motes, rooftop cats and a smog sky.
- Blade Runner dressing: neon corner tubes, parapet tube wraps, facade band courses and projecting sign boxes on the tenements, giant voxel mega-ads with framed glyph fields and baked scanlines on tall buildings, plus animated holo-billboards (procedural glyphs, scanlines, flicker, bright sweeps) standing off the rooftops of the tallest towers.
- Neon respects the day/night cycle: every tube and ad powers down to dark glass in daylight, and at night a bright chase runs up the facades like the LED walls of the big cities, while the holo-billboards fade to a faint ghost by day.

## Run it

Just open `index.html` (double-click) — or serve it:

```sh
python3 -m http.server
```

## Controls

- drag to orbit · scroll to zoom · right-drag to pan
- `1`–`8` camera presets (skyline, grand spire, corpo palace, shrine hill, arasaka tower, dockyard, neon gate trail, night market)
- `T` fast-forward time (1× / 20×) · `N` new city (random seed)
- Top-right panel: time, speed, bloom, exposure, smog/fog, quality, and toggles for citizens, traffic, rain, lanterns, smog and stars.