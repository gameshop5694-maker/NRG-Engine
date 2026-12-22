#pragma once
// NRG Engine - top level runtime
#include "nrg/Scene.hpp"

namespace nrg {

class Engine {
public:
    Scene& scene() { return scene_; }
    float time() const { return time_; }
    void update(float dt);
    void loadSampleScene(); // rotating 3D cube + ground + 2D sprite
private:
    Scene scene_;
    float time_ = 0;
};

} // namespace nrg
