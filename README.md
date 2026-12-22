# NRG Engine

ကိုယ်ပိုင် Native Game Engine — အစကနေ ဆောက်နေတာ။ Unity / Godot / PlayCanvas / Roblox ပုံစံကို ရည်ရွယ်ပြီး 2D + 3D နှစ်မျိုးလုံး၊ language အစုံ scripting ကို အဆင့်ဆင့် ထည့်သွားမယ်။

## Architecture

```
engine/            C++17 core (platform independent)
  include/nrg/     Math.hpp, Scene.hpp, Engine.hpp
  src/             Scene graph, hierarchy, behaviours, sample scene
platform/ios/      UIKit + Metal renderer (Objective-C++)
tests/             Core unit tests
.github/workflows/ CI: core tests + unsigned IPA build (macOS runner)
```

- **Core**: Vec/Mat math (column-major, Metal clip space), entity hierarchy,
  world matrices, behaviour update hooks
- **Renderer (iOS)**: Metal pipeline, depth buffer, 3D cube/quad,
  2D sprite ortho pass, touch-drag orbit camera
- **Sample scene**: rotating cube, orbiting child cube, ground, 2D badge

## Build

Core tests (any host):
```sh
cmake -S . -B build && cmake --build build && ctest --test-dir build
```

iOS IPA: push to `main` — GitHub Actions builds an **unsigned** IPA artifact.
Install on iPhone by signing it yourself (AltStore / Sideloadly), or add an
Apple Developer certificate for TestFlight/App Store.

## Roadmap

- v0.1 ✅ Core math + scene graph + Metal renderer + IPA CI
- v0.2 ✅ Editor UI, Unity/Unreal-style layout (menu/toolbar, hierarchy, viewport gizmo, inspector, content browser, console, scene/game tabs, landscape)
- v0.3 Asset loading (.glb models, textures), materials, lighting
- v0.4 Scripting hosts: Lua first, then JavaScript; C# later
- v0.5 Physics, audio, input system, animation
- v0.6 Android (Vulkan) + Windows/macOS editor builds
