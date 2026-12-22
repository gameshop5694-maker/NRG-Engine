#include "nrg/Engine.hpp"
#include <cassert>
#include <cmath>
#include <cstdio>

static bool near(float a, float b) { return std::fabs(a - b) < 1e-4f; }

int main() {
    // Math: translation lands in column 3
    nrg::Mat4 t = nrg::Mat4::translation({1, 2, 3});
    assert(near(t.m[12], 1) && near(t.m[13], 2) && near(t.m[14], 3));

    // Scene + hierarchy + behaviour update
    nrg::Engine engine;
    engine.loadSampleScene();
    assert(engine.scene().entities().size() == 5);
    float before = engine.scene().entities()[1].transform.rotationEuler.y;
    engine.update(0.5f);
    float after = engine.scene().entities()[1].transform.rotationEuler.y;
    assert(after > before);
    assert(near(engine.time(), 0.5f));

    // World matrix of child includes parent offset
    const nrg::Entity* moon = nullptr;
    for (auto& e : engine.scene().entities())
        if (e.name == "MoonCube") moon = &e;
    assert(moon != nullptr);
    nrg::Mat4 w = engine.scene().worldMatrix(*moon);
    float dist = std::sqrt(w.m[12]*w.m[12] + w.m[14]*w.m[14]);
    assert(dist > 1.5f); // orbiting at radius 2.2 (rotated)

    // Editor operations: remove + clear
    nrg::EntityId moonId = moon->id;
    assert(engine.scene().removeEntity(moonId));
    assert(engine.scene().entities().size() == 4);
    assert(!engine.scene().removeEntity(9999));
    engine.scene().clear();
    assert(engine.scene().entities().empty());

    std::printf("NRG Engine core tests: ALL PASS\n");
    return 0;
}
