# 🏯 Voxel Pagoda City

A huge, living, procedurally generated Japanese city of pagodas — built as **one self-contained `index.html`** (no build step, no assets, Three.js from CDN).

![voxel pagoda city](https://img.shields.io/badge/three-0.186.1-blue) ![seeded](https://img.shields.io/badge/seed-deterministic-orange)

## What it is

- A 640 × 640 voxel island with a walled imperial city: grand 13-tier pagoda, palace, temple hill with a 5-pagoda cluster, castle tenshu, harbour, and a mountain path of 60 torii gates.
- Everything is generated from a seed: terrain → river & canals → city wall → street plan → districts → landmarks → houses → bridges → lanterns → trees → rice terraces → meshing → life.
- Same seed, same city, on every machine. Share a city as a link: `index.html?seed=12345`.
- Chunked greedy-ish face meshing with per-vertex ambient occlusion, day/night cycle, bloom, instanced citizens, boats, koi, birds, petals, fireflies and a night sky-lantern festival.

## Run it

Just open `index.html` (double-click) — or serve it:

```sh
python3 -m http.server
```

## Controls

- drag to orbit · scroll to zoom · right-drag to pan
- `1`–`8` camera presets (overview, grand pagoda, palace, temple hill, castle, harbour, torii mountain, night festival)
- `T` fast-forward time (1× / 20×) · `N` new city (random seed)
- Top-right panel: time, speed, bloom, exposure, fog, quality, life toggles.