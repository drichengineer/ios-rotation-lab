#include <metal_stdlib>
using namespace metal;

struct LabVertex {
    float4 position [[position]];
    float2 centered;
};

vertex LabVertex labVertex(uint index [[vertex_id]]) {
    const float2 corners[] = { float2(-1, -1), float2(3, -1), float2(-1, 3) };
    const float2 point = corners[index];
    return { float4(point, 0, 1), point * float2(0.5, -0.5) };
}

static float repeatCentered(float coordinate, float spacing) {
    return coordinate - spacing * floor(coordinate / spacing + 0.5);
}

static bool inside(float2 point, float2 halfSize) {
    return all(abs(point) < halfSize);
}

static float3 vehicle(float3 background, float2 point, float3 paint) {
    if (!inside(point, float2(12, 24))) return background;
    if (inside(point - float2(0, -6), float2(8, 6))) return float3(0.08, 0.12, 0.15);
    if (inside(point - float2(0, 14), float2(8, 4))) return float3(0.14);
    if (inside(float2(abs(point.x), point.y) - float2(8, -20), float2(3, 2))) return float3(1, 0.96, 0.8);
    return paint;
}

fragment float4 labRoad(LabVertex input [[stage_in]],
                        constant float2 &viewport [[buffer(0)]],
                        constant float4 &world [[buffer(1)]]) {
    const float2 p = input.centered * viewport;
    const float travel = world.x * 4;
    const float x = abs(p.x);
    float3 color = float3(0.25, 0.39, 0.18);

    if (x > 116) {
        const float row = floor((p.y - travel) / 145 + 0.5);
        const float2 tree = float2(x - (160 + 55 * fract(row * 0.618)),
                                  repeatCentered(p.y - travel, 145));
        if (length((tree - float2(8, 10)) / float2(22, 31)) < 1) color = float3(0.12, 0.24, 0.13);
        if (length(tree / float2(23, 28)) < 1) color = float3(0.18, 0.32, 0.15);
    } else {
        color = x < 104 ? float3(0.22, 0.23, 0.24) : float3(0.54, 0.52, 0.42);
        if (abs(x - 3) < 1) color = float3(1, 0.78, 0.12);
        if (abs(x - 94) < 1 || (abs(x - 49) < 1 && abs(repeatCentered(p.y - travel, 64)) < 13)) {
            color = float3(0.88);
        }
        const float2 traffic = float2(p.x + 68, repeatCentered(p.y + travel * 1.75 + 100, 440));
        color = vehicle(color, traffic, float3(0.22, 0.55, 0.82));
    }
    color = vehicle(color, p - float2(45 + world.y, world.z), float3(1, 0.72, 0.07));
    return float4(color, 1);
}

struct MenuQuad {
    float4 rect;
    float4 rgba;
    float4 parameters;
};

struct MenuVertex {
    float4 position [[position]];
    float2 uv;
};

vertex MenuVertex menuVertex(uint index [[vertex_id]], constant MenuQuad &quad [[buffer(0)]]) {
    const float2 corners[] = { float2(0, 0), float2(0, 1), float2(1, 0), float2(1, 1) };
    const float2 uv = corners[index];
    const float2 point = quad.rect.xy + uv * quad.rect.zw;
    return { float4(point / quad.parameters.xy * float2(2, -2), 0, 1), uv };
}

fragment float4 menuFragment(MenuVertex input [[stage_in]], constant MenuQuad &quad [[buffer(0)]],
                             texture2d<float> textMask [[texture(0)]]) {
    float coverage;
    if (quad.parameters.w > 0) {
        constexpr sampler linearSampler(coord::normalized, address::clamp_to_edge, filter::linear);
        coverage = textMask.sample(linearSampler, input.uv).a;
    } else {
        const float radius = min(quad.parameters.z, min(quad.rect.z, quad.rect.w) / 2);
        const float2 halfSize = quad.rect.zw / 2;
        const float2 q = abs((input.uv - 0.5) * quad.rect.zw) - halfSize + radius;
        const float distance = length(max(q, float2(0))) + min(max(q.x, q.y), 0.0) - radius;
        const float pixel = max(fwidth(distance), 0.001);
        coverage = 1 - smoothstep(-pixel / 2, pixel / 2, distance);
    }
    return float4(quad.rgba.rgb, quad.rgba.a * coverage);
}
