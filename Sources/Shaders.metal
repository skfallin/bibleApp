#include <metal_stdlib>
using namespace metal;

// Keep in step with BookView.Uniforms.
struct Uniforms {
    float2 page;      // page size, points
    float2 normal;
    float2 tangent;
    float2 origin;    // book point in the screen's corner
    float originX;    // spine position on screen, points
    float radius;     // cylinder radius
    float maxRadius;
    float side;       // 1: sheet on the right, -1: on the left
    float corner;     // sheet corner radius
    float pixel;      // book points per pixel
    float crease;     // spine shading strength
    float turning;    // 0 when the book lies flat
};

struct Varying { float4 position [[position]]; };

vertex Varying bookVertex(uint id [[vertex_id]]) {
    float2 p = float2((id << 1) & 2, id & 2);
    return { float4(p * 2 - 1, 0, 1) };
}

// Signed distance to the sheet. Only the free corners are rounded.
static float sheetDistance(float2 q, constant Uniforms &u) {
    float r = q.x > u.page.x * 0.5 ? u.corner : 0;
    float2 d = abs(q - u.page * 0.5) - u.page * 0.5 + r;
    return length(max(d, 0)) + min(max(d.x, d.y), 0.0) - r;
}

static float3 sample(texture2d<float> t, float x, float y, constant Uniforms &u) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float f = x / u.page.x;
    return t.sample(s, float2(u.side > 0 ? f : 1 - f, y / u.page.y), level(0)).rgb;
}

// Shadows on cream paper are brown, not grey.
constant float3 warmth = float3(0.80, 0.92, 1.0);

static float3 creaseShade(float x, constant Uniforms &u) {
    float a = abs(x);
    return 1 - u.crease * (0.26 * exp(-a / 5) + 0.15 * exp(-a / 30)) * warmth;
}

// Less than one colour step of noise, so soft shadows do not show bands.
static float4 finish(float3 colour, float2 pixel) {
    float noise = fract(52.9829189 * fract(dot(pixel, float2(0.06711056, 0.00583715))));
    return float4(colour + (noise - 0.5) / 255, 1);
}

fragment float4 bookFragment(Varying in [[stage_in]],
                             constant Uniforms &u [[buffer(0)]],
                             texture2d<float> still [[texture(0)]],   // facing page, does not move
                             texture2d<float> front [[texture(1)]],   // sheet, side being left
                             texture2d<float> back [[texture(2)]],    // sheet, side being revealed
                             texture2d<float> under [[texture(3)]]) { // page beneath the sheet
    float2 p = in.position.xy * u.pixel + u.origin;
    p.x = (p.x - u.originX) * u.side;

    float3 below = (p.x < 0 ? sample(still, p.x + u.page.x, p.y, u)
                            : sample(u.turning > 0 ? under : front, p.x, p.y, u)) * creaseShade(p.x, u);
    if (u.turning == 0) return finish(below, in.position.xy);

    float r = max(u.radius, 0.001);
    float d = dot(p - u.tangent, u.normal);
    float lift = saturate(u.radius / u.maxRadius);
    float beforeCrest = saturate((r - d) / u.pixel + 0.5);
    float x = saturate(d / r);

    // Side still facing the reader: flat up to the tangent, then climbing the cylinder.
    float2 q1 = d > 0 ? p + u.normal * (r * asin(x) - d) : p;
    float cover1 = saturate(0.5 - sheetDistance(q1, u) / u.pixel) * beforeCrest * step(0.0, q1.x);
    float3 c1 = sample(front, q1.x, q1.y, u) * creaseShade(q1.x, u) * (1 - 0.35 * x * x);
    below = mix(below, c1, cover1);

    // Side folded over the top.
    float s2 = d > 0 ? r * (M_PI_F - asin(x)) : M_PI_F * r - d;
    float2 q2 = p + u.normal * (s2 - d);

    // Shadow of the folded part, a tight one at the contact and a wide soft one.
    float2 mirrored = p + u.normal * (M_PI_F * r - 2 * d);
    float away = length(max(float2(sheetDistance(mirrored, u), d - r), 0));
    float shadow = 0.20 * exp(-away / (3 + 7 * lift)) + 0.20 * exp(-away / (10 + 42 * lift));
    shadow *= smoothstep(0.0, 0.25, lift) * 0.8 + 0.2 * smoothstep(0.0, 0.02, lift);
    below *= 1 - shadow * warmth;

    float edge = sheetDistance(q2, u);
    float cover2 = saturate(0.5 - edge / u.pixel) * beforeCrest * step(0.0, q2.x);
    float3 c2 = sample(back, u.page.x - q2.x, q2.y, u) * creaseShade(q2.x, u);
    c2 = mix(c2, c2 * sample(front, q2.x, q2.y, u), 0.05);          // faint print from the other side
    float bend = 0.10 * exp(-max(r - d, 0.0) / (r * 1.6)) + 0.20 * x * x * x;
    c2 *= 1 - bend * smoothstep(0.0, 0.15, lift);
    c2 *= 1 + 0.035 * exp(-pow((d + r * 0.9) / (r * 0.8), 2)) * lift;   // light catching the curve
    c2 *= 1 - 0.10 * smoothstep(-1.2, 0.0, edge) * lift;               // paper thickness
    return finish(mix(below, c2, cover2), in.position.xy);
}
