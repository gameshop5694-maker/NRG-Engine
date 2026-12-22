# NRG ENGINE — Platform Specification (summary of owner's spec, 2026-12-22)

**One Platform. Multiple Engines. Unlimited Possibilities.**

NRG ENGINE is a multi-engine game development platform: manage Unity, Unreal,
Godot, PlayCanvas, Defold and Roblox workflows from one place, on iPhone/iPad/PC
browser, with GitHub as source storage and cloud builds (GitHub Actions).

## Dashboard sections
Home · My Projects · Engine Manager · Build History · Templates ·
Assets Manager · GitHub Integration · Cloud Build · Settings · Documentation

## Engines & languages
| Engine | Languages | Targets | Notes |
|---|---|---|---|
| NRG Native (own) | C++ | iOS first | this repo's core + Metal editor |
| Unity | C#, ShaderLab/HLSL | iOS/Android/Windows/WebGL | build adapter; user's own Unity license |
| Godot | GDScript, C#, C++ | iOS/Android/Windows/Web | open source, headless export |
| PlayCanvas | JS/TS | Web + wrappers | web editor/preview |
| Unreal | C++, Blueprint | iOS/Android/Windows | build adapter; user's own license, heavy runners |
| Defold | Lua | iOS/Android/Windows/Web | open, headless bob build |
| Roblox | Luau | Roblox platform | workflow only, not native export |

Licensing reality: Unity/Unreal editors cannot be embedded/hosted by NRG.
NRG manages projects/repos and runs each engine's official build tooling in
CI with the user's own accounts/licenses. Godot/Defold/PlayCanvas are open.

## Project model
Name, ID, icon, description, engine + version, language, type, directory,
GitHub repo/branch, last modified, size, build status, created date.
Actions: create, import, open, edit, duplicate, rename, export, delete.

## Editor workspace
Viewport (2D/3D, perspective/ortho, grid, snap, gizmo), Hierarchy,
Inspector (transform/components/material/physics/scripts/animation),
Asset Browser, Script Editor (C#/C++/GDScript/JS/TS/Lua/Luau, highlighting,
autocomplete, multi-file, GitHub sync).

## GitHub integration
GitHub App / OAuth (never PATs in frontend), repo import/create/clone,
branches, commits, push/pull, source browser, auto-sync.

## Cloud build
Config: project, engine+version, platform, Debug/Release, arch, app name,
version, bundle ID, output name. Pipeline: init → clone → install engine →
configure → import assets → compile → package → upload artifact.
Live logs, progress, history, failure reports.

## Export
iOS IPA (macOS+Xcode, signing), Android APK/AAB, Windows EXE, Web HTML/WASM.

## Assets & templates
Characters/weapons/vehicles/buildings/environments/maps/textures/materials/
animations/audio/VFX/UI. Templates: 2D platformer/shooter/RPG/top-down/puzzle;
3D FPS/TPS/open world/racing/survival/horror/RPG/multiplayer.

## Design system
BG #080D16 · Secondary #101A2A · Panel #0E1624 · Blue #1688FF ·
Neon #00B7FF · Text #EDF3FF · Secondary text #8494AD ·
Success #32D49A · Error #FF4D67. Responsive: iPhone / iPad / PC.

## Architecture (target)
React+TypeScript frontend · Node/Express backend · PostgreSQL ·
GitHub App auth · GitHub Actions build workers (macOS/Android/Windows) ·
WebGL/WebGPU preview. Security: encrypted credentials, isolated workers,
rate limiting, access control, protected artifacts/logs.

## Roadmap
1. Core platform: dashboard, UI system, GitHub, projects, engine selection, auth
2. Engine integration adapters (Godot/Defold/PlayCanvas first — open;
   Unity/Unreal via user licenses; Roblox workflow)
3. Editor system: viewport, hierarchy, inspector, assets, script editor
4. Cloud build: Actions queue, workers, logs, history, artifacts
5. Export: IPA, APK/AAB, EXE, Web
6. Advanced: marketplace, templates, multiplayer, collaboration, monitoring
