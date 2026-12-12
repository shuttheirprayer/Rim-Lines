#version 150

uniform sampler2D DiffuseSampler;
uniform sampler2D DepthSampler;
uniform vec2 OutSize;
uniform vec3 RimData;
uniform vec4 RimColor;
uniform vec4 DepthData;
uniform vec2 FogData;
uniform float InPlace;

in vec2 texCoord;
out vec4 fragColor;

float saturate(float value) { return clamp(value, 0.0, 1.0); }
float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

float linearizeDepth(float depth) {
    return (DepthData.z * DepthData.w)
            / max(DepthData.w - depth * (DepthData.w - DepthData.z), 0.00001);
}

float edgeMask(float zCenter) {
    vec2 texel = 1.0 / max(OutSize, vec2(1.0));
    vec2 offset = texel * clamp(RimData.x, 1.0, 12.0);
    vec2 minUv = texel * 0.5;
    vec2 maxUv = vec2(1.0) - minUv;
    float dzTR = linearizeDepth(textureLod(DepthSampler, clamp(texCoord + offset, minUv, maxUv), 0.0).r) - zCenter;
    float dzBL = linearizeDepth(textureLod(DepthSampler, clamp(texCoord - offset, minUv, maxUv), 0.0).r) - zCenter;
    float dzTL = linearizeDepth(textureLod(DepthSampler, clamp(texCoord + vec2(-offset.x, offset.y), minUv, maxUv), 0.0).r) - zCenter;
    float dzBR = linearizeDepth(textureLod(DepthSampler, clamp(texCoord + vec2(offset.x, -offset.y), minUv, maxUv), 0.0).r) - zCenter;
    float maxBehind = max(max(dzTR, dzBL), max(dzTL, dzBR));
    float edgeness = max(abs(dzTR - dzBL), abs(dzTL - dzBR));
    float discontinuity = max(abs(dzTR + dzBL), abs(dzTL + dzBR));
    float discontinuityRatio = discontinuity / max(edgeness, 0.00001);
    float relativeDepth = maxBehind / max(zCenter, 1.0);
    float relativeEdge = edgeness / max(zCenter, 1.0);
    float baseThreshold = max(DepthData.x, 0.01) * 0.33;
    return smoothstep(baseThreshold, baseThreshold * 2.2, relativeDepth)
            * smoothstep(baseThreshold * 0.5, baseThreshold * 1.2, relativeEdge)
            * smoothstep(0.18, 0.42, discontinuityRatio);
}

void main() {
    float depth = textureLod(DepthSampler, texCoord, 0.0).r;
    float zCenter = linearizeDepth(depth);
    float fade = depth < 0.999999 ? saturate(1.0 - zCenter / max(DepthData.y, 1.0)) : 0.0;
    if (FogData.y > FogData.x) fade *= 1.0 - smoothstep(FogData.x, FogData.y, zCenter);
    vec3 color = vec3(0.0);
    float mask = 0.0;
    if (fade > 0.0 || InPlace < 0.5) {
        color = textureLod(DiffuseSampler, texCoord, 0.0).rgb;
        float lit = RimData.z > 0.0 ? smoothstep(RimData.z, RimData.z * 3.0, luma(color)) : 1.0;
        mask = fade * lit;
        if (mask > 0.0) mask *= edgeMask(zCenter);
    }
    if (mask <= 0.0) {
        if (InPlace > 0.5) discard;
        fragColor = vec4(color, 1.0);
        return;
    }
    vec3 sceneTint = normalize(max(sqrt(max(color, vec3(0.0))), vec3(0.00001)));
    vec3 tint = RimColor.rgb * mix(vec3(1.0), sceneTint, max(clamp(RimColor.a, 0.0, 1.0), 0.68));
    vec3 glow = sqrt(max(color, vec3(0.04))) * tint * RimData.y;
    fragColor = vec4(max(1.0 - (1.0 - color) * (1.0 - clamp(glow * mask, 0.0, 1.0)), vec3(0.0)), 1.0);
}
