#include "nrg/Engine.hpp"
#include <cmath>

namespace nrg {

void Engine::update(float dt) {
    time_ += dt;
    scene_.update(dt, time_);
}

void Engine::loadSampleScene() {
    // 3D: ground
    Entity& ground = scene_.createEntity("Ground");
    ground.mesh = MeshType::Quad3D;
    ground.transform.position = {0, -1.2f, 0};
    ground.transform.rotationEuler = {-1.5708f, 0, 0};
    ground.transform.scale = {8, 8, 1};
    ground.color = {0.16f, 0.20f, 0.28f, 1};

    // 3D: rotating cube (native behaviour script)
    Entity& cube = scene_.createEntity("HeroCube");
    cube.mesh = MeshType::Cube;
    cube.transform.position = {0, 0.1f, 0};
    cube.color = {0.95f, 0.45f, 0.15f, 1};
    cube.onUpdate = [](Entity& e, float dt, float time) {
        e.transform.rotationEuler.y += dt * 0.9f;
        e.transform.rotationEuler.x = std::sin(time * 0.7f) * 0.35f;
        e.transform.position.y = 0.1f + std::sin(time * 1.6f) * 0.25f;
    };

    // 3D: orbiting small cube, child of a pivot (hierarchy test)
    Entity& pivot = scene_.createEntity("OrbitPivot");
    pivot.onUpdate = [](Entity& e, float dt, float) {
        e.transform.rotationEuler.y -= dt * 1.4f;
    };
    Entity& moon = scene_.createEntity("MoonCube", pivot.id);
    moon.mesh = MeshType::Cube;
    moon.transform.position = {2.2f, 0.6f, 0};
    moon.transform.scale = {0.35f, 0.35f, 0.35f};
    moon.color = {0.25f, 0.75f, 0.95f, 1};

    // 2D: sprite quad in screen space (ortho pass)
    Entity& badge = scene_.createEntity("Badge2D");
    badge.mesh = MeshType::Sprite2D;
    badge.transform.position = {-0.78f, 0.82f, 0};
    badge.transform.scale = {0.16f, 0.16f, 1};
    badge.color = {0.20f, 0.90f, 0.45f, 1};
    badge.onUpdate = [](Entity& e, float dt, float) {
        e.transform.rotationEuler.z += dt * 1.2f;
    };
}

} // namespace nrg
