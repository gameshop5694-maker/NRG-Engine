#include "nrg/Scene.hpp"

namespace nrg {

Entity& Scene::createEntity(const std::string& name, EntityId parent) {
    Entity e;
    e.id = nextId_++;
    e.name = name;
    e.parent = parent;
    entities_.push_back(std::move(e));
    return entities_.back();
}

Entity* Scene::find(EntityId id) {
    for (auto& e : entities_) if (e.id == id) return &e;
    return nullptr;
}
const Entity* Scene::find(EntityId id) const {
    for (const auto& e : entities_) if (e.id == id) return &e;
    return nullptr;
}

Mat4 Scene::worldMatrix(const Entity& e) const {
    Mat4 local = e.transform.matrix();
    if (e.parent == kInvalidEntity) return local;
    const Entity* p = find(e.parent);
    if (!p) return local;
    return worldMatrix(*p) * local;
}

bool Scene::removeEntity(EntityId id) {
    for (auto& e : entities_)
        if (e.parent == id) e.parent = kInvalidEntity;
    for (auto it = entities_.begin(); it != entities_.end(); ++it)
        if (it->id == id) { entities_.erase(it); return true; }
    return false;
}

void Scene::clear() { entities_.clear(); }

void Scene::update(float dt, float time) {
    for (auto& e : entities_)
        if (e.visible && e.onUpdate) e.onUpdate(e, dt, time);
}

} // namespace nrg
