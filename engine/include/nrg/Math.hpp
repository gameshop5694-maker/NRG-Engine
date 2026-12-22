#pragma once
// NRG Engine - core math (column-major, Metal/Vulkan friendly)
#include <cmath>

namespace nrg {

struct Vec2 { float x = 0, y = 0; };
struct Vec3 {
    float x = 0, y = 0, z = 0;
    Vec3 operator+(const Vec3& o) const { return {x + o.x, y + o.y, z + o.z}; }
    Vec3 operator-(const Vec3& o) const { return {x - o.x, y - o.y, z - o.z}; }
    Vec3 operator*(float s) const { return {x * s, y * s, z * s}; }
};
struct Color { float r = 1, g = 1, b = 1, a = 1; };

inline float dot(const Vec3& a, const Vec3& b) { return a.x*b.x + a.y*b.y + a.z*b.z; }
inline Vec3 cross(const Vec3& a, const Vec3& b) {
    return {a.y*b.z - a.z*b.y, a.z*b.x - a.x*b.z, a.x*b.y - a.y*b.x};
}
inline Vec3 normalize(Vec3 v) {
    float len = std::sqrt(dot(v, v));
    return len > 0 ? v * (1.0f / len) : v;
}

// Column-major 4x4: m[col*4 + row]
struct Mat4 {
    float m[16] = {1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1};
    static Mat4 identity() { return Mat4{}; }
    static Mat4 translation(Vec3 t) {
        Mat4 r; r.m[12] = t.x; r.m[13] = t.y; r.m[14] = t.z; return r;
    }
    static Mat4 scaling(Vec3 s) {
        Mat4 r; r.m[0] = s.x; r.m[5] = s.y; r.m[10] = s.z; return r;
    }
    static Mat4 rotationX(float a) {
        Mat4 r; float c = std::cos(a), s = std::sin(a);
        r.m[5] = c; r.m[6] = s; r.m[9] = -s; r.m[10] = c; return r;
    }
    static Mat4 rotationY(float a) {
        Mat4 r; float c = std::cos(a), s = std::sin(a);
        r.m[0] = c; r.m[2] = -s; r.m[8] = s; r.m[10] = c; return r;
    }
    static Mat4 rotationZ(float a) {
        Mat4 r; float c = std::cos(a), s = std::sin(a);
        r.m[0] = c; r.m[1] = s; r.m[4] = -s; r.m[5] = c; return r;
    }
    // Metal clip space: z in [0,1]
    static Mat4 perspective(float fovYRad, float aspect, float nearZ, float farZ) {
        Mat4 r{};
        float f = 1.0f / std::tan(fovYRad * 0.5f);
        r.m[0] = f / aspect; r.m[5] = f;
        r.m[10] = farZ / (nearZ - farZ); r.m[11] = -1;
        r.m[14] = (farZ * nearZ) / (nearZ - farZ); r.m[15] = 0;
        r.m[1]=r.m[2]=r.m[3]=r.m[4]=r.m[6]=r.m[7]=r.m[8]=r.m[9]=r.m[12]=r.m[13]=0;
        return r;
    }
    static Mat4 ortho(float l, float rgt, float b, float t, float n, float f) {
        Mat4 r;
        r.m[0] = 2.0f / (rgt - l); r.m[5] = 2.0f / (t - b);
        r.m[10] = 1.0f / (n - f);
        r.m[12] = -(rgt + l) / (rgt - l); r.m[13] = -(t + b) / (t - b);
        r.m[14] = n / (n - f);
        return r;
    }
    static Mat4 lookAt(Vec3 eye, Vec3 target, Vec3 up) {
        Vec3 fwd = normalize(target - eye);
        Vec3 right = normalize(cross(fwd, up));
        Vec3 up2 = cross(right, fwd);
        Mat4 r;
        r.m[0] = right.x; r.m[4] = right.y; r.m[8]  = right.z;
        r.m[1] = up2.x;   r.m[5] = up2.y;   r.m[9]  = up2.z;
        r.m[2] = -fwd.x;  r.m[6] = -fwd.y;  r.m[10] = -fwd.z;
        r.m[12] = -dot(right, eye); r.m[13] = -dot(up2, eye); r.m[14] = dot(fwd, eye);
        return r;
    }
};

inline Mat4 operator*(const Mat4& a, const Mat4& b) {
    Mat4 r;
    for (int col = 0; col < 4; ++col)
        for (int row = 0; row < 4; ++row) {
            float sum = 0;
            for (int k = 0; k < 4; ++k) sum += a.m[k*4 + row] * b.m[col*4 + k];
            r.m[col*4 + row] = sum;
        }
    return r;
}

struct Transform {
    Vec3 position{0, 0, 0};
    Vec3 rotationEuler{0, 0, 0}; // radians, XYZ order
    Vec3 scale{1, 1, 1};
    Mat4 matrix() const {
        return Mat4::translation(position)
             * Mat4::rotationY(rotationEuler.y)
             * Mat4::rotationX(rotationEuler.x)
             * Mat4::rotationZ(rotationEuler.z)
             * Mat4::scaling(scale);
    }
};

} // namespace nrg
