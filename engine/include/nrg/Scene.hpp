#pragma once
// NRG Engine - scene graph: entities, hierarchy, behaviours (script hooks)
#include "nrg/Math.hpp"
#include <cstdint>
#include <functional>
#include <string>
#include <vector>

namespace nrg {

using EntityId = uint32_t;
constexpr EntityId kInvalidEntity = 0;

enum class MeshType { None, Cube, Quad3D, Sprite2D };

struct Entity {
    EntityId id = kInvalidEntity;
    std::string name;
    EntityId parent = kInvalidEntity;
    Transform transform;
    MeshType mesh = MeshType::None;
    Color color{1, 1, 1, 1};
    bool visible = true;
    // Behaviour = native script hook. Lua/JS hosts will bind here later.
    std::function<void(Entity&, float dt, float time)> onUpdate;
};

class Scene {
public:
    Entity& createEntity(const std::string& name, EntityId parent = kInvalidEntity);
    Entity* find(EntityId id);
    const Entity* find(EntityId id) const;
    const std::vector<Entity>& entities() const { return entities_; }
    Mat4 worldMatrix(const Entity& e) const;
    void update(float dt, float time);
    bool removeEntity(EntityId id); // children become roots
    void clear();
private:
    std::vector<Entity> entities_;
    EntityId nextId_ = 1;
};

} // namespace nrg
