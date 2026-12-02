-- GPU half: one shader, three meshes (terrain, actor billboards, blob
-- shadows) and a ground-plane overlay quad.
--
-- The terrain shader samples the live flat render of the map by world pixel
-- (see mesher.lua).  Actors are camera-facing billboards whose every
-- fragment carries the depth of the character's feet, so a sprite is hidden
-- by what stands in front of it and never sliced by the tree behind it --
-- the same promise the engine's flat OAM priorities make.

local use = ...
local Buildings = use("building_data")
local Landmarks = use("landmarks")
local Anne=use("ssanne_departure")
local StoryEvents=use("story_events")
local PuzzleVisuals=use("puzzle_visuals")
local Extra = use("extra_objects")
local Grass = use("tall_grass")
local Hedge = use("hedges")
local Fence = use("fences")
local Deck = use("wooden_decks")
local Coast = use("coastal_objects")
local Atmosphere = use("atmosphere")
local Scene = {}
local mountainRenderer
function Scene.setMountainRenderer(m) mountainRenderer = m end
function Scene.registerMountainSurface(pos, grid)
  if mountainRenderer then mountainRenderer.registerSurface(pos, grid) end
end

Scene.FORMAT = {
  { "VertexPosition", "float", 3 },
  { "VertexTexCoord", "float", 2 },
  { "BillOffset", "float", 2 },
  { "VertexColor", "byte", 4 },
}

-- Billboards: the quad faces the camera so a sprite keeps its authored
-- height, but its depth is taken from an UPRIGHT plane through the feet
-- (scale the view ray by t until it meets that plane -- same screen point,
-- different depth).  Upright depth is what makes a character in front of a
-- wall stay in front of all of it, and one behind a tree get hidden by it,
-- with no leaning sprite clipping into whatever stands north of it.
-- Scaling by t makes w vary across the quad, so the sample coordinate is
-- carried pre-multiplied by w and divided back per fragment: screen-affine
-- for billboards (k = w), ordinary perspective-correct for terrain (k = 1).
local SHADER = [[
#ifndef LOVE_HIGHP_OR_MEDIUMP
#define LOVE_HIGHP_OR_MEDIUMP
#endif
// highp where the GPU has it: sample coordinates run into the thousands,
// which a phone's mediump (fp16) varyings cannot carry precisely
varying LOVE_HIGHP_OR_MEDIUMP vec3 vSampleK;
varying LOVE_HIGHP_OR_MEDIUMP float vDepth;
varying LOVE_HIGHP_OR_MEDIUMP vec2 vWorld;
varying float vZ; // height above the ground (terrain): night light fades up walls
varying LOVE_HIGHP_OR_MEDIUMP vec2 vArt; // where in the art (mesh space px): the windows' mask
// reflections: the scene drawn again mirrored in the water's plane.
// (One uniform per stage: a uniform shared by both must match in
// precision, and a phone's vertex stage defaults to highp, its pixel stage
// to mediump -- the shader would not link.)

// Shared between vertex and pixel stages: the exact *geometry* offset.
// Native ground art is positioned by world XY, never by the original map's
// shifted/perspective artwork lookup coordinates.
uniform LOVE_HIGHP_OR_MEDIUMP vec2 uShift; // terrain built in a neighbouring map's coordinates
#ifdef VERTEX
varying LOVE_HIGHP_OR_MEDIUMP vec2 vRevealXY;
uniform mat4 uView;
uniform mat4 uProj;
uniform float uLocalUV; // foliage UVs remain local when geometry moves across maps
uniform float uKRef; // ~camera distance: keeps the billboard weight near 1
uniform vec2 uBillN; // world direction (xy) a billboard's upright plane faces
uniform float uWaterZ; // height of the water's surface (the mirror)
uniform float uMirrorV; // 1 while drawing the mirrored pass
uniform float uTimeV;   // seconds (vertex stage copy)
uniform float uGrassWind; // grass-only tip sway; roots fixed
uniform float uRockLift;
uniform float uWindV;   // wind: how far foliage sways (0 = still)
// grass that parts: up to 12 points (mesh space xy, radius, weight) where
// someone walks through tall grass, or just did
uniform vec4 uPartV[12];
uniform float uPartOn;
attribute vec2 BillOffset;

vec4 position(mat4 transform_projection, vec4 vertex_position) {
  // mirrored pass: everything flipped through the water's plane (a
  // character upside down below its own feet)
  // wind: foliage (vertex alpha flags 0.2/0.3 walls, 0.7/0.9 tops, terrain
  // only) leans and swings, more the higher it stands -- a function of the
  // position alone, so neighbouring faces move together and never part
  vec2 xy = vertex_position.xy;
  if (uGrassWind > 0.5) {
    float tip = clamp(1.0 - VertexTexCoord.y, 0.0, 1.0);
    float phase = dot(xy + uShift, vec2(0.09, 0.07));
    xy += vec2(sin(uTimeV * 1.55 + phase), 0.4 * cos(uTimeV * 1.2 + phase)) * (0.48 * tip * tip);
  }
  if (uWindV > 0.0) {
    float f = VertexColor.a;
    float sw = (step(0.15, f) - step(0.35, f)) + (step(0.65, f) - step(0.95, f));
    float hgt = clamp(vertex_position.z / 24.0, 0.0, 1.0);
    float ph = vertex_position.x * 0.11 + vertex_position.y * 0.07;
    xy += vec2(sin(uTimeV * 1.6 + ph) + 0.35 * sin(uTimeV * 2.9 + ph * 1.7),
               0.45 * sin(uTimeV * 1.15 + ph * 1.3)) * (uWindV * hgt * sw);
  }
  // tall grass parts around whoever walks through it: low swaying
  // foliage (not tree crowns) bends away from them and flattens a little,
  // the tips most, and springs back as they leave (the weights fade)
  float zz = vertex_position.z + uRockLift;
  if (uPartOn > 0.5) {
    float f2 = VertexColor.a;
    float sw2 = (step(0.15, f2) - step(0.35, f2)) + (step(0.65, f2) - step(0.95, f2));
    float low = sw2 * step(0.3, zz) * (1.0 - step(14.0, zz));
    if (low > 0.5) {
      float tip = clamp(zz / 8.0, 0.0, 1.0);
      for (int i = 0; i < 12; i++) {
        vec4 pp = uPartV[i];
        if (pp.w > 0.0) {
          vec2 d = xy - pp.xy;
          float dist = length(d);
          float k = clamp(1.0 - dist / pp.z, 0.0, 1.0);
          k = k * k * pp.w;
          xy += (dist > 0.01 ? d / dist : vec2(0.0, 1.0)) * k * 7.0 * tip;
          zz -= zz * 0.75 * k;
        }
      }
    }
  }
  float z = mix(zz, 2.0 * uWaterZ - zz, uMirrorV);
  vec4 anchor = uView * vec4(xy + uShift, z, 1.0);
  vec3 viewPos = anchor.xyz;
  viewPos.xy += vec2(BillOffset.x, BillOffset.y * (1.0 - 2.0 * uMirrorV));
  float bill = step(0.001, abs(BillOffset.x) + abs(BillOffset.y));
  // the upright plane a character stands in faces the camera across the
  // ground (straight south, or turned with CAMERA TURN)
  vec3 n = (uView * vec4(uBillN, 0.0, 0.0)).xyz;
  float den = dot(n, viewPos);
  float t = 1.0;
  if (bill > 0.5 && abs(den) > 0.0001) {
    t = clamp(dot(n, anchor.xyz) / den, 0.5, 1.5);
  }
  vec4 clip = uProj * vec4(viewPos * t, 1.0);
  // k only has to be proportional to w; dividing by the camera distance
  // keeps (sample * k) small enough for fp16 instead of in the millions
  float k = mix(1.0, clip.w / uKRef, bill);
  vSampleK = vec3((VertexTexCoord.xy + uShift * (1.0 - uLocalUV)) * k, k);
  vDepth = -viewPos.z;
  vRevealXY = viewPos.xy;
  vWorld = vertex_position.xy; // mesh space, same as the light bake
  vArt = VertexTexCoord.xy;
  vZ = vertex_position.z + uRockLift;
  return clip;
}
#endif

#ifdef PIXEL
uniform Image uTex;
// Native-resolution per-map ground art; source atlas remains for roofs,
// buildings, wall textures, water, trees, characters, and indoor maps.
uniform Image uNewGround;
uniform Image uLedgeSoil;
uniform float uLedgeSoilOn;
uniform float uNewGroundOn;
uniform float uStrictNativeGround; // Test45: never use captured ROM art for terrain tops
uniform LOVE_HIGHP_OR_MEDIUMP vec4 uNewGroundRect;
uniform LOVE_HIGHP_OR_MEDIUMP vec2 uOrigin;
uniform LOVE_HIGHP_OR_MEDIUMP vec2 uSize;
uniform vec4 uFog;       // rgb, strength
uniform vec2 uFogRange;  // view depth where fog starts / is total
uniform float uEdge;     // 1 = fade where the source texture runs out
uniform float uCutout;   // alpha below this is discarded
uniform float uLit;      // 1 while drawing terrain: vertex alpha = "top" flag
uniform float uTerrain;  // 1 while drawing terrain (vertex alpha holds flags)
uniform Image uLight;    // baked light: r = sun, g = ambient occlusion
uniform vec4 uLightRect; // world origin xy, size zw of the bake
uniform vec3 uShadow;    // colour a fully shadowed top is multiplied by
uniform vec4 uDark;      // dark cave: Flash circle centre xy (mesh space), radius, on
uniform float uDarkWarm; // the Flash light warm like a torch (0 = plain)
uniform vec3 uTint;      // time of day: the colour everything is lit with
uniform float uDesat;    // ...and how much colour is washed out first (moonlight)
uniform float uFountainFlow;
uniform float uCaveWater;
uniform float uTime;     // seconds, for the water's ripple
uniform float uSeaStrength;
uniform float uSeaMaskMode;
uniform Image uSeaMask;
uniform vec2 uSeaWorldOrigin;
uniform LOVE_HIGHP_OR_MEDIUMP vec3 uSeaEye;
uniform vec3 uSeaSkyTop;
uniform vec3 uSeaSkyBottom;
uniform float uNight;    // 0 day .. 1 night: lamps, doorways and windows light up
uniform float uWinOn;    // 1: the light bake carries the windows' mask (its lower half)
uniform float uWinLife;  // LIVED-IN WINDOWS: each window its own (some dark, warm or cool)
uniform float uWinPhase; // 0..63: a step every quarter hour, for the odd window switching
uniform float uBuildWin; // 1 window (including ship glass), 2 entrance glass, 3 lamp atlas, 4 separate bulb
uniform float uAtmosphere; // 1 shaft, 2 forest pool, 3 lamp halo
uniform float uAtmosNight;
uniform Image uRefl;     // the mirrored pass (reflections), screen space
uniform float uReflOn;   // how strongly water shows it (0 = off)
uniform vec2 uScreen;    // target size in pixels
uniform float uWaterLvl; // water surface height (pixel stage copy)
uniform float uMirror;   // 1 while drawing the mirrored pass (pixel stage)
uniform float uActors;   // 1 while drawing characters (vertex alpha 0.988 = blinking)
uniform vec4 uSilhouette; // GLB-only occlusion RGBA, set by the NPC adapter
uniform Image uCloud;    // cloud shadows: a tiling pattern, r = cloud
uniform float uCloudOn;  // how dark a cloud's shadow is (0 = none)
uniform LOVE_HIGHP_OR_MEDIUMP vec2 uCloudXY; // the pattern's drift + this pass's shift (world px)
uniform float uCloudK;   // 1 / the pattern's size in world px
uniform float uStars;    // night sky: stars twinkling in the water (0 = none)
uniform float uFoam;     // shore foam and waves (0 = off)
uniform float uFalls;    // waterfalls streaming (0 = off)
uniform LOVE_HIGHP_OR_MEDIUMP vec3 uSlot; // atlas: first slot row (px), slot height, feet row

const vec3 LUM = vec3(0.299, 0.587, 0.114);
// face: light; eye: darker than face (a dark-grey pixel counts too)
bool lightPx(vec4 t) { return t.a > 0.5 && dot(t.rgb, LUM) > 0.58; }
bool midPx(vec4 t) { return t.a > 0.5 && dot(t.rgb, LUM) < 0.5; }

uniform int uMapMaskCount;
uniform LOVE_HIGHP_OR_MEDIUMP vec4 uMapMasks[8];
uniform float uMapClipOn;
uniform float uRevealOn;
uniform float uRoofOnlyReveal;
uniform float uRoofFade;

#define REVEAL_MAX 6
uniform int uRevealCount;
uniform LOVE_HIGHP_OR_MEDIUMP vec4 uRevealTargets[REVEAL_MAX];
varying LOVE_HIGHP_OR_MEDIUMP vec2 vRevealXY;
float revealCoverage(float depth, vec2 xy) {
  float coverage = 0.0;
  for (int ri=0; ri<REVEAL_MAX; ri++) {
    if (ri < uRevealCount) {
      vec4 target = uRevealTargets[ri];
      if (depth > 0.5 && depth < target.z - 1.0) {
        vec2 delta = xy * (target.z / depth) - target.xy;
        float dist = length(delta / vec2(10.0, 15.0));
        coverage = max(coverage, target.w * (1.0 - smoothstep(0.72, 1.0, dist)));
      }
    }
  }
  return clamp(coverage, 0.0, 1.0);
}
// Ordered, fixed-pixel coverage: no alpha sorting, no transparent depth writes.
// The retained pixels show the obstruction; the other pixels expose the real 3D actor.
float revealPattern(vec2 sc) {
  vec2 q=mod(floor(sc),4.0);
  vec2 a=mod(q,2.0); vec2 b=floor(q/2.0);
  float low=2.0*mod(a.x+a.y,2.0)+a.y;
  float high=2.0*mod(b.x+b.y,2.0)+b.y;
  return (low*4.0+high+0.5)/16.0;
}

uniform LOVE_HIGHP_OR_MEDIUMP vec4 uMapClip;
vec4 effect(vec4 color, Image unused, vec2 tc, vec2 sc) {
  LOVE_HIGHP_OR_MEDIUMP vec2 mapXY = vWorld + uShift;
  if (uMapClipOn > 0.5 && (mapXY.x < uMapClip.x || mapXY.y < uMapClip.y || mapXY.x >= uMapClip.z || mapXY.y >= uMapClip.w)) discard;
  for (int mi = 0; mi < 8; mi++) {
    if (mi < uMapMaskCount) {
      LOVE_HIGHP_OR_MEDIUMP vec4 r = uMapMasks[mi];
      if (mapXY.x >= r.x && mapXY.y >= r.y && mapXY.x < r.z && mapXY.y < r.w) discard;
    }
  }
  // highp: the atlas runs to thousands of pixels; in a phone's mediump a
  // one-pixel step there rounds away (the blink's neighbour lookups saw
  // the same pixel again, so no eye ever matched)
  LOVE_HIGHP_OR_MEDIUMP vec2 uv = (vSampleK.xy / vSampleK.z - uOrigin) / uSize;
  // Separate soft additive atmosphere pass. No lighting bake or actor effects.
  if (uAtmosphere > 0.5) {
    float fog = clamp((vDepth-uFogRange.x)/max(1.0,uFogRange.y-uFogRange.x),0.0,1.0);
    float fade = 1.0-fog*fog*uFog.a;
    float n = clamp(uAtmosNight,0.0,1.0);
    vec3 hue = mix(vec3(1.0,0.73,0.36),vec3(0.53,0.76,1.0),n);
    float a;
    if (uAtmosphere < 1.5) {
      float edge = 1.0-smoothstep(0.02,0.5,abs(uv.x-0.5));
      a = edge*edge*smoothstep(0.0,0.10,uv.y)*(1.0-smoothstep(0.55,1.0,uv.y))*mix(0.14,0.085,n);
    } else {
      float radial = 1.0-smoothstep(0.0,0.5,length(uv-vec2(0.5)));
      a = radial*radial*mix(0.16,0.10,n);
      if (uAtmosphere > 2.5) { hue=vec3(1.0,0.77,0.41);a=radial*radial*0.30*n; }
    }
    return vec4(hue,a*fade);
  }
  // Only the NPC adapter enables this pass, using its animated GLB mesh.
  // Preserve the same texture cutout as the visible model; never reflect ghosts.
  if (uSilhouette.a > 0.0) {
    if (uMirror > 0.5 || Texel(uTex, uv).a < uCutout) discard;
    return uSilhouette;
  }
  // Soil wall flag is reserved for vertical ledges, not walkable ground.
  if (uRoofFade > 0.0 && uMirror < 0.5 && revealPattern(sc) < uRoofFade) discard;
  if ((uRevealOn > 0.5 && uRoofOnlyReveal > 0.5)
      && uMirror < 0.5 && uRevealCount > 0) {
    if (revealPattern(sc) < revealCoverage(vDepth, vRevealXY)) discard;
  }
  // water surface (alpha flag 0.97): the art sways a pixel or so, in slow
  // crossing waves, and catches the odd glint
  float water = uTerrain * (step(0.955, color.a) - step(0.985, color.a));
  if (uSeaMaskMode > 0.5) {
    water = uSeaMaskMode > 2.5 ? uTerrain : 0.0;
    if (uSeaMaskMode < 1.5 && uTerrain > 0.5) water = step(0.5, Texel(uSeaMask, uv).r);
  }
  // V6: explicit coastal land/water split. No animated sea material on elevated land.
  if (uTerrain > 0.5 && uSeaMaskMode > 0.5 && uSeaMaskMode < 1.5) {
    if (abs(color.a - 0.10) < 0.008) { if (water > 0.5) discard; water = 0.0; }
    if (abs(color.a - 0.12) < 0.008) { if (water < 0.5) discard; water = 1.0; }
    if (abs(color.a - 0.14) < 0.008) water = 1.0;
  }
  float pond = 0.0;
  if (uTerrain > 0.5 && uSeaMaskMode > 0.5 && uSeaMaskMode < 1.5) {
    float pm = 1.0-step(0.75, Texel(uSeaMask, uv).a);
    if (abs(color.a-0.16)<0.008) { if (pm<0.5) discard; pond=1.0; water=0.0; }
    if (abs(color.a-0.18)<0.008) { if (pm>0.5) discard; water=0.0; }
    if (abs(color.a-0.20)<0.008) { if (pm<0.5) discard; pond=2.0; water=0.0; }
  }
  float soilWall = uTerrain * (step(0.04, color.a) - step(0.06, color.a));
  float coastWall = uTerrain * (step(0.063, color.a) - step(0.087, color.a));
  float coastMetal = coastWall * step(0.075, color.a);
  if (soilWall > 0.5 || coastWall > 0.5) water = 0.0;
  vec2 wave = vec2(sin(vWorld.y * 0.45 + uTime * 1.7),
                   sin(vWorld.x * 0.35 + vWorld.y * 0.2 + uTime * 1.3)) * 0.9;
  // Keep native tile sampling fixed: no ripples leaking onto adjacent land.
  // mirrored pass: only what stands above the water is reflected (the
  // water surface itself, and anything under it, is not)
  if (uMirror > 0.5 && vZ < uWaterLvl + 0.5) discard;
  vec4 c;
  if (water > 0.5 && (uSeaStrength > 0.0 || uSeaMaskMode > 2.5)) c = vec4(0.055, 0.29, 0.48, 1.0);
  else c = Texel(uTex, uv);
  // The art texture coordinates are *not* the terrain's XY on elevations:
  // heightfield.lua shifts their Y to keep cliffs/walls aligned with 2D art.
  // Sampling the replacement map with those art coordinates exposed old ROM
  // pixels on slopes, terrace edges, and across connected-map boundaries.
  // 0.60 flags true ground tops. During the low flat BACKDROP pass only,
  // a 2.0 uNewGroundOn value paints custom ground in otherwise visible holes.
  // Roofs, walls, water surfaces and actors do not gain the 0.60 flag.
  float foliageGroundCap = uTerrain * (step(0.575, color.a) - step(0.585, color.a));
  float baseGround = uTerrain * (step(0.59, color.a) - step(0.605, color.a))
                   + foliageGroundCap + step(1.5, uNewGroundOn);
  if ((uNewGroundOn > 0.5 || uStrictNativeGround > 0.5) && baseGround > 0.5) {
    LOVE_HIGHP_OR_MEDIUMP vec2 gxy = vWorld + uShift;
    LOVE_HIGHP_OR_MEDIUMP vec2 gUV = (gxy - uNewGroundRect.xy) / uNewGroundRect.zw;
    // Backdrop pass (uNewGroundOn==2): never display captured ROM art in
    // cells without native ground coverage. The flat, original 2D capture
    // used to form a repeating roof/tile "carpet" beyond the meshed area.
    // Leave those pixels empty for scenic filler or sky behind the mesh.
    // Strict Test45: genuine 3D ground tops must have a native texture pixel.
    // Missing coverage reveals empty space rather than old tiles.
    if (uNewGroundOn > 0.5 && gUV.x >= 0.0 && gUV.y >= 0.0
        && gUV.x < 1.0 && gUV.y < 1.0) {
      vec4 painted = Texel(uNewGround, gUV);
      if (painted.a > 0.5) {
        c = painted;
      } else if (foliageGroundCap > 0.5) {
        // Solid, neutral grass support in the exceptionally rare gap where
        // a native-ground PNG has no tile coverage (no sky showing through).
        c = vec4(0.43, 0.61, 0.33, 1.0);
      } else if (uNewGroundOn > 1.5 || uStrictNativeGround > 0.5) {
        discard;
      }
    } else if (foliageGroundCap > 0.5) {
      c = vec4(0.43, 0.61, 0.33, 1.0);
    } else if (uNewGroundOn > 1.5 || uStrictNativeGround > 0.5) {
      discard;
    }
  }
  float glint = pow(max(0.0, sin(vWorld.x * 0.21 + vWorld.y * 0.13 + uTime * 0.9)
                    * sin(vWorld.y * 0.31 - uTime * 1.1)), 12.0);
  // Sea uses an opaque procedural material, not the original water artwork.
  if (water > 0.5 && (uSeaStrength > 0.0 || uSeaMaskMode > 2.5)) c = vec4(0.055, 0.29, 0.48, 1.0);
  if (soilWall > 0.5) {
    // Axis-aligned vertical skirts: X+Y advances along either wall axis;
    // height supplies the second coordinate, never the flat ground UV.
    // A mirrored tile repeats every 48 world pixels (3 metatiles).
    LOVE_HIGHP_OR_MEDIUMP vec2 rockUV = vec2(mapXY.x + mapXY.y, -vZ) / 48.0;
    c = mix(vec4(0.6355, 0.5536, 0.4525, 1.0), Texel(uLedgeSoil, fract(rockUV)), uLedgeSoilOn);
  }
  if (coastWall > 0.5) {
    vec2 wallXY=vec2(mapXY.x+mapXY.y,-vZ);
    vec3 soil=mix(vec3(0.52,0.45,0.37),Texel(uLedgeSoil,fract(wallXY/48.0)).rgb,uLedgeSoilOn);
    // Ribbed steel retaining panels: stronger posts, seams and a cap strip
    // so Cycling Road reads more like an elevated supported structure.
    float panel=mod(wallXY.x,32.0);
    float rib=1.0-smoothstep(1.2,2.4,abs(panel-16.0));
    float seam=1.0-smoothstep(0.35,1.05,min(panel,32.0-panel));
    float cap=1.0-smoothstep(0.35,1.2,abs(mod(wallXY.y,12.0)-1.0));
    float band=0.90+0.10*sin(wallXY.y*0.27+wallXY.x*0.015);
    vec3 steelBase=mix(vec3(0.34,0.38,0.40)*band,vec3(0.62,0.66,0.69),rib);
    vec3 steel=mix(steelBase,vec3(0.74,0.78,0.80),cap*0.45)*(1.0-seam*0.34);
    c=vec4(mix(soil,steel,coastMetal),1.0);
  }
  if (c.a < uCutout) discard;
  // Coastal land treatment: the shoreline stays on the original terrain
  // surface, but grass immediately beside real sea tiles becomes a sandy
  // beach band. Nearby diagonal/cardinal sea samples soften square corners
  // visually without changing collision or the true water boundary.
  if (uSeaMaskMode > 0.5 && uSeaMaskMode < 1.5 && baseGround > 0.5 && water < 0.5) {
    LOVE_HIGHP_OR_MEDIUMP vec2 spx = vec2(1.0) / uSize;
    float prox = 0.0;
    float sw = 0.0;
    float s1 = 1.0;
    prox += Texel(uSeaMask, uv + vec2( spx.x*1.5, 0.0)).r * s1;
    prox += Texel(uSeaMask, uv + vec2(-spx.x*1.5, 0.0)).r * s1;
    prox += Texel(uSeaMask, uv + vec2(0.0,  spx.y*1.5)).r * s1;
    prox += Texel(uSeaMask, uv + vec2(0.0, -spx.y*1.5)).r * s1;
    prox += Texel(uSeaMask, uv + vec2( spx.x*1.5,  spx.y*1.5)).r * 0.85;
    prox += Texel(uSeaMask, uv + vec2(-spx.x*1.5,  spx.y*1.5)).r * 0.85;
    prox += Texel(uSeaMask, uv + vec2( spx.x*1.5, -spx.y*1.5)).r * 0.85;
    prox += Texel(uSeaMask, uv + vec2(-spx.x*1.5, -spx.y*1.5)).r * 0.85;
    sw += 4.0 * s1 + 4.0 * 0.85;
    float s2 = 0.72;
    prox += Texel(uSeaMask, uv + vec2( spx.x*3.0, 0.0)).r * s2;
    prox += Texel(uSeaMask, uv + vec2(-spx.x*3.0, 0.0)).r * s2;
    prox += Texel(uSeaMask, uv + vec2(0.0,  spx.y*3.0)).r * s2;
    prox += Texel(uSeaMask, uv + vec2(0.0, -spx.y*3.0)).r * s2;
    prox += Texel(uSeaMask, uv + vec2( spx.x*3.0,  spx.y*3.0)).r * 0.58;
    prox += Texel(uSeaMask, uv + vec2(-spx.x*3.0,  spx.y*3.0)).r * 0.58;
    prox += Texel(uSeaMask, uv + vec2( spx.x*3.0, -spx.y*3.0)).r * 0.58;
    prox += Texel(uSeaMask, uv + vec2(-spx.x*3.0, -spx.y*3.0)).r * 0.58;
    sw += 4.0 * s2 + 4.0 * 0.58;
    float s3 = 0.34;
    prox += Texel(uSeaMask, uv + vec2( spx.x*5.0, 0.0)).r * s3;
    prox += Texel(uSeaMask, uv + vec2(-spx.x*5.0, 0.0)).r * s3;
    prox += Texel(uSeaMask, uv + vec2(0.0,  spx.y*5.0)).r * s3;
    prox += Texel(uSeaMask, uv + vec2(0.0, -spx.y*5.0)).r * s3;
    sw += 4.0 * s3;
    prox = prox / max(sw, 0.001);
    float coastN = 0.6 + 0.4 * fract(sin(dot(floor((mapXY + uShift) / 2.0), vec2(12.9898, 78.233))) * 43758.5453);
    prox = clamp(prox + (sin(mapXY.x * 0.22 + mapXY.y * 0.17) * 0.06
                     + sin(mapXY.x * 0.51 - mapXY.y * 0.29) * 0.04) * coastN, 0.0, 1.0);
    float sandBand = smoothstep(0.04, 0.62, prox);
    if (sandBand > 0.0) {
      float speck = 0.82 + 0.18 * sin(mapXY.x * 0.9 + mapXY.y * 0.35)
                         * sin(mapXY.y * 0.72 - mapXY.x * 0.21);
      vec3 drySand = mix(vec3(0.80, 0.73, 0.52), vec3(0.92, 0.85, 0.64), coastN) * speck;
      vec3 wetSand = mix(vec3(0.61, 0.56, 0.40), vec3(0.77, 0.70, 0.52), coastN) * (0.96 + 0.04 * speck);
      float wet = smoothstep(0.22, 0.9, prox);
      vec3 sand = mix(drySand, wetSand, wet * 0.6);
      c.rgb = mix(c.rgb, sand, clamp(sandBand * 0.94, 0.0, 1.0));
    }
  }
  // Blinking.  Nobody marked where the eyes are on Gen 3's sprites, so they
  // are found by their shape while a character blinks: in the face band of
  // its atlas slot, a short dark stroke (up to 4 pixels tall and 2 wide --
  // RSE eyes are a dark-grey pixel over a black one, often doubled) with
  // face both above and below it and face beside it.  It is painted over
  // with the face above it.  Hair and outlines run on for more than 4
  // pixels (or are dark beside dark), so they stay.
  float blinkFlag = uActors * step(0.97, color.a) * (1.0 - step(0.995, color.a));
  if (blinkFlag > 0.5 && c.a > 0.5 && dot(c.rgb, LUM) < 0.5) {
    LOVE_HIGHP_OR_MEDIUMP float ly = mod(uv.y * uSize.y - uSlot.x, uSlot.y);
    // (the whole upper body: measured on a real NPC its eyes sat only 10
    // pixels above its feet, below where a 16x32 sprite's face would be)
    if (ly > uSlot.z - 40.0 && ly < uSlot.z - 6.0) {
      LOVE_HIGHP_OR_MEDIUMP vec2 px = vec2(1.0) / uSize;
      vec4 skin = vec4(0.0);
      bool up = false, dn = false, side = false;
      for (int k = 1; k <= 4; k++) {
        vec4 t = Texel(uTex, uv - vec2(0.0, float(k) * px.y));
        // the face above an eye is skin -- warm -- not a white shirt (whose
        // dark collar and buttons are not eyes)
        if (lightPx(t)) { up = t.r > t.b + 0.06; skin = t; break; }
        if (!midPx(t)) break;
      }
      for (int k = 1; k <= 4; k++) {
        vec4 t = Texel(uTex, uv + vec2(0.0, float(k) * px.y));
        if (lightPx(t)) { dn = true; break; }
        if (!midPx(t)) break;
      }
      for (int k = 1; k <= 2; k++) {
        vec4 t = Texel(uTex, uv - vec2(float(k) * px.x, 0.0));
        if (lightPx(t)) { side = true; break; }
        if (!midPx(t)) break;
      }
      if (!side) {
        for (int k = 1; k <= 2; k++) {
          vec4 t = Texel(uTex, uv + vec2(float(k) * px.x, 0.0));
          if (lightPx(t)) { side = true; break; }
          if (!midPx(t)) break;
        }
      }
      if (up && dn && side) c.rgb = skin.rgb;
    }
  }
  // alpha flags (mesher.lua): >= 0.6 top, 0.15..0.95 Emerald-style leaf
  // (exact bands: 0.2 / 0.7 are swaying foliage that is not a leaf canopy)
  float leaf = uTerrain * ((step(0.25, color.a) - step(0.35, color.a))
                         + (step(0.85, color.a) - step(0.95, color.a)));
  // RSE draws its round tree crowns on a teal background: on a canopy that
  // teal is the shadow between crowns, so it turns a deep leaf green
  float tealness = clamp((c.b / max(c.r, 0.02) - 1.15) * 4.0, 0.0, 1.0) * step(c.g * 0.5, c.b);
  c.rgb = mix(c.rgb, vec3(0.26, 0.64, 0.17) * c.g, leaf * tealness);
  vec3 raw = c.rgb; // the art itself, before shading (window test)
  if (uFountainFlow > 0.5) {
    float ripple=0.5+0.5*sin(uv.y*22.0-uTime*5.0+uv.x*17.0);
    c.rgb=mix(c.rgb,vec3(0.77,0.91,0.97),0.24*ripple);
  }
  c.rgb *= color.rgb;
  if (uCaveWater > 0.5) {
    float ripple=0.5+0.5*sin(vWorld.x*0.17+vWorld.y*0.24-uTime*2.4);
    float streak=pow(max(0.0,sin(vWorld.x*0.12-vWorld.y*0.28+uTime*1.3)),10.0);
    c.rgb=c.rgb*(0.92+0.12*ripple)+vec3(0.025,0.045,0.055)*streak;
  }
  float top = step(0.6, color.a) * uLit;
  LOVE_HIGHP_OR_MEDIUMP vec2 luv = (vWorld - uLightRect.xy) / uLightRect.zw;
  // (with the windows' mask below it, the light is the upper half)
  if (uWinOn > 0.5) luv.y = clamp(luv.y, 0.0, 1.0 - 2.0 / uLightRect.w) * 0.5;
  vec4 L = Texel(uLight, luv);
  vec3 light = mix(uShadow, vec3(1.0), L.r) * L.g;
  c.rgb *= mix(vec3(1.0), light, top);
  // clouds drifting over: their shadows slide across the ground, the walls
  // and the people alike
  if (uCloudOn > 0.0) {
    float cl = Texel(uCloud, (vWorld + uCloudXY) * uCloudK).r;
    c.rgb *= 1.0 - uCloudOn * cl;
  }
  float alphaMul = mix(color.a, 1.0, max(max(uLit, uTerrain), blinkFlag));
  float f = clamp((vDepth - uFogRange.x) / max(1.0, uFogRange.y - uFogRange.x), 0.0, 1.0);
  vec2 e = min(uv, vec2(1.0) - uv) * uSize;
  float edge = clamp(min(e.x, e.y) / 24.0, 0.0, 1.0);
  f = max(f * f, (1.0 - edge) * uEdge) * uFog.a;
  vec3 lit = mix(c.rgb, vec3(dot(c.rgb, vec3(0.299, 0.587, 0.114))), uDesat) * uTint;
  if (uNight > 0.0) {
    // night lights: the pools of lamplight and doorway light baked into the
    // light texture (blue = 1 - glow), in warm colour, not moonlight
    // (on terrain fading out a storey up: a doorway lights the wall
    // around the door, not the eaves above it)
    // (terrain and characters only: the flat map shown where the voxels
    // have not reached yet lies in the current map's coordinates, the
    // light bake in the mesh's -- crossing into the next map, it showed a
    // ghost of the last town's lamplight out in the fields)
    float pool = (1.0 - L.b) * uNight * mix(1.0, clamp(1.0 - vZ / 26.0, 0.0, 1.0), uTerrain)
      * max(uTerrain, uActors);
    // (plus a little warm light of its own: lawn lit only by recolouring
    // stayed green)
    lit = mix(lit, c.rgb * vec3(1.08, 0.86, 0.58) + vec3(0.16, 0.11, 0.04), pool * 0.9);
    // lit windows: the panes heightfield.lua found in the buildings' art
    // (the bake's lower half, by where in the art this pixel is: a tall
    // building's upper floors on its top faces as much as its walls).
    // In a window's 4 px block only the pixels of the pane's own shade
    // glow, not its frame.  One texel read, nothing searched per pixel.
    float sideWall = step(0.04, color.a) * (1.0 - step(0.06, color.a));
    if (uWinOn > 0.5 && uTerrain > 0.5 && leaf < 0.5 && water < 0.5 && sideWall < 0.5) {
      LOVE_HIGHP_OR_MEDIUMP vec2 wb = (floor(vArt / 4.0) + 0.5) * 4.0;
      LOVE_HIGHP_OR_MEDIUMP vec2 wuv = (wb - uLightRect.xy) / uLightRect.zw;
      if (wuv.x > 0.0 && wuv.x < 1.0 && wuv.y > 0.0 && wuv.y < 1.0) {
        vec4 W = Texel(uLight, vec2(wuv.x, 0.5 + wuv.y * 0.5));
        if (W.r > 0.5) {
          float l = dot(raw, LUM);
          // (green: the glass's test -- a light pane is what is lighter
          // than the parting brightness, a dark one what is darker; never
          // the frame, nor anything warm beside it)
          float lightPane = step(0.5, W.g);
          float thr = (W.g - 0.5 * lightPane) * 2.008;
          float pane = mix(1.0 - step(thr, l), step(thr, l) * (1.0 - step(W.a, l)), lightPane)
            * step(raw.r - 0.03, raw.b);
          float on = 1.0;
          vec3 warm = vec3(1.0, 0.83, 0.52);
          if (uWinLife > 0.5) {
            // LIVED-IN WINDOWS: each window its own, by its place on the
            // map (the same in every build): about one in four dark, the
            // rest a little brighter or dimmer, a few a cooler lamp; and
            // one in eight, every quarter of an hour or so, switches
            // (h comes ready from the light texture; everything here
            // stays small -- a phone works in half precision)
            float h = W.b;
            float h2 = fract(h * 13.0);
            float flip = step(h2, 0.125) * step(0.5, fract((uWinPhase + h * 11.0) * 0.618));
            float lit1 = step(0.27, h);
            on = abs(lit1 - flip) * (0.62 + 0.38 * fract(h * 7.0));
            warm = mix(warm, vec3(0.96, 0.9, 0.74), step(0.82, fract(h * 3.7)));
          }
          lit = mix(lit, warm * (0.62 + 0.42 * l), pane * on * uNight * 0.82);
        }
      }
    }
  }
  // Only preclassified glass faces of the imported building atlas glow.
  if (uBuildWin > 0.5 && uNight > 0.0) {
    float glassL = dot(raw, LUM);
    vec3 warm = vec3(1.0, 0.76, 0.39) * (0.80 + 0.20 * glassL);
    float glow = 0.93;
    if (uBuildWin > 1.5 && uBuildWin < 2.5) {
      // Blue entrance glass retains its original daytime texture; at night
      // match the warm interior light of adjacent windows.
      warm = vec3(1.0,0.78,0.43)*(0.86+0.14*glassL);glow=0.98;
    } else if (uBuildWin > 2.5 && uBuildWin < 3.5) {
      // Cycling Road lamp atlas: only the pale bulb strip emits, not metal posts.
      glow *= step(0.700,uv.x)*(1.0-step(0.941,uv.x));
    }
    lit = mix(lit, warm, uNight * glow);
  }
  // Procedural stepped sea relief, confined to the original sea polygons.
  // The ray walks a small virtual height slab; no terrain displacement.
  if (water > 0.5 && uSeaStrength > 0.0) {
    vec2 world = vWorld + uSeaWorldOrigin;
    vec3 eye = normalize(uSeaEye - vec3(mapXY, vZ));
    // Green mask channel stores distance to actual land, in native pixels.
    float shoreD = 32.0;
    if (uSeaMaskMode > 0.5 && uSeaMaskMode < 1.5) shoreD = Texel(uSeaMask, uv).g * 32.0;
    float shoreNoise = sin(world.x*0.24+world.y*0.17)*1.3 + sin(world.x*0.47-world.y*0.31)*0.65;
    float coastD = max(0.0, shoreD + shoreNoise);
    float shallows = 1.0-smoothstep(2.0,24.0,coastD);
    float amp = (3.0 + 6.0*uSeaStrength)*mix(1.0,0.48,shallows);
    vec2 ray = eye.xy / max(0.23, eye.z);
    float phase = floor(uTime*20.0)/20.0;
    vec2 q = floor(world);
    float hit = 0.0;
    for (int j=0; j<12; j++) {
      float level = amp * (1.0-float(j)/11.0);
      vec2 probe = floor(world + ray*level);
      float bend = 0.85*sin(probe.x*0.017-probe.y*0.031+phase*0.37);
      float a = probe.x*0.15+probe.y*0.062-phase*1.6+bend;
      float b = probe.x*0.058+probe.y*0.132+phase*1.05;
      float swell = 0.83+0.17*sin(probe.x*0.025+probe.y*0.014-phase*0.48);
      float h = floor(amp*clamp((0.50+0.35*sin(a)+0.15*sin(b))*swell,0.0,1.0));
      if (h >= level) { q=probe; hit=h; break; }
    }
    float a = q.x*0.15+q.y*0.062-phase*1.6+0.85*sin(q.x*0.017-q.y*0.031+phase*0.37);
    float b = q.x*0.058+q.y*0.132+phase*1.05;
    vec3 n = normalize(vec3(vec2(-0.39*cos(a)-0.09*cos(b),-0.16*cos(a)-0.20*cos(b))*mix(1.0,0.38,shallows),1.0));
    vec3 reflected = reflect(-eye,n);
    float skyBand = floor(clamp(reflected.z,0.0,1.0)*12.0)/12.0;
    vec3 skyColor = mix(uSeaSkyBottom,uSeaSkyTop,skyBand);
    float fresnel = 0.18+0.62*pow(1.0-clamp(dot(n,eye),0.0,1.0),2.0);
    float crest = smoothstep(0.48,0.94,0.5+0.35*sin(a)+0.15*sin(b));
    float face = 0.72+0.28*max(0.0,dot(n,normalize(vec3(-0.5,-0.35,0.8))));
    vec3 deep = mix(vec3(0.035,0.19,0.36),vec3(0.12,0.49,0.67),clamp(hit/max(amp,0.01),0.0,1.0))*uTint;
    deep = mix(deep,vec3(0.19,0.58,0.55)*uTint,shallows*0.8);
    vec3 sea = mix(deep*face,skyColor,fresnel*mix(1.0,0.58,shallows));
    sea += crest*(0.11+0.19*uSeaStrength)*skyColor;
    // Readable traveling crests on the same opaque sea surface. World-space
    // phase keeps the wave train independent of camera motion/map promotion.
    vec2 wp = floor(world / 1.5) * 1.5;
    float wa = wp.x*0.15 + wp.y*0.062 - phase*1.6
             + 0.85*sin(wp.x*0.017-wp.y*0.031+phase*0.37);
    float wb = wp.x*0.058 + wp.y*0.132 + phase*1.05;
    float swellCrest = sin(wa) + 0.14*sin(wb);
    float broadCrest = smoothstep(0.43,0.94,swellCrest);
    float narrowCrest = smoothstep(0.83,1.04,swellCrest);
    float broken = smoothstep(-0.55,0.45,sin(wp.x*0.085-wp.y*0.18+phase*0.55)
                   + 0.3*sin(wp.x*0.29+wp.y*0.11-phase*0.8));
    float strength = clamp(uSeaStrength,0.0,1.0);
    float offshore = smoothstep(7.0,23.0,coastD);
    // Dark troughs and pale ridges are visible even under a flat sky.
    sea *= 1.0 - (1.0-smoothstep(-0.87,-0.15,swellCrest))*0.23*strength*offshore;
    sea = mix(sea, vec3(0.31,0.69,0.80)*uTint,
              broadCrest*offshore*(0.10+0.24*strength));
    // Repeated breakers travel from 25 px offshore toward the beach.
    // Fade each front before it wraps, and avoid the clamped deep-water mask.
    float run = fract(phase*(0.36+0.14*strength));
    float bendShore = sin(wp.x*0.10+wp.y*0.083)*1.15;
    float front = mix(25.0,0.7,run);
    float envelope = smoothstep(0.01,0.13,run)*(1.0-smoothstep(0.83,1.0,run));
    float frontDist = coastD-front+bendShore;
    float breaker = (1.0-smoothstep(0.5,2.1,abs(frontDist)))*envelope;
    float wake = (1.0-smoothstep(1.0,5.5,frontDist))*step(0.0,frontDist)*envelope*0.25;
    float rim = (1.0-smoothstep(0.35,2.3,coastD))*(0.65+0.35*sin(phase*2.4+wp.x*0.06+wp.y*0.05));
    float fleck = 0.72+0.28*step(0.0,sin(wp.x*2.3+wp.y*1.7+phase));
    vec3 foamCol = mix(vec3(0.89,0.97,0.96)*uTint,skyColor,0.12);
    float whitecap = narrowCrest*broken*offshore*(0.28+0.62*strength);
    float shoreFoam = max(rim*0.75,max(breaker*(0.57+0.4*strength),wake))*fleck;
    sea = mix(sea,foamCol,clamp(max(whitecap,shoreFoam),0.0,0.94));
    lit = clamp(sea,0.0,1.0);
  }
  if (pond > 0.5) {
    vec2 q=vWorld+uSeaWorldOrigin;
    float t=uTime;
    float a=sin(q.x*0.28+q.y*0.11-t*0.85);
    float b=sin(q.y*0.33-q.x*0.08+t*0.61);
    float ripple=0.5+0.5*a*b;
    float shine=pow(max(0.0,a*b),10.0);
    vec3 calm=mix(vec3(0.055,0.30,0.32),vec3(0.18,0.46,0.42),0.30+0.55*ripple)*uTint;
    if (pond>1.5) {
      calm=mix(vec3(0.08,0.36,0.55),vec3(0.23,0.59,0.70),0.30+0.45*ripple)*uTint;
    }
    lit=mix(calm,uSeaSkyBottom,0.09+0.12*shine)+shine*vec3(0.11,0.17,0.14)*uTint;
  }
  // reflections on water: the mirrored scene at this very pixel, swayed
  // by the same waves as the water's art
  if (uReflOn > 0.0 && water > 0.5) {
    vec4 R = Texel(uRefl, (sc + wave * 2.5) / uScreen);
    lit = mix(lit, R.rgb, R.a * uReflOn);
  }
  // the shore: foam along the water's edge, and every few seconds a wave
  // rolling in, a line of foam that runs up to the beach and fades
  // (the light bake's alpha: 0 at the edge, 1 out at sea)
  if (uFoam > 0.0 && water > 0.5) {
    float sh = 1.0 - L.a;
    if (sh > 0.0) {
      float n = sin(vWorld.x * 0.13 + vWorld.y * 0.05) + 0.6 * sin(vWorld.x * 0.041 - vWorld.y * 0.09);
      float ph = fract(uTime * 0.2 + n * 0.12);
      float line = (1.0 - smoothstep(0.0, 0.15, abs(sh - ph))) * smoothstep(0.05, 0.45, ph);
      float edge = smoothstep(0.5, 0.9, sh) * (0.8 + 0.2 * sin(uTime * 1.1 + n * 3.0));
      float bub = fract(sin(dot(floor((vWorld + wave * 1.5) / 2.0), vec2(12.9898, 78.233))) * 43758.5453);
      // (white enough to read on a phone: at half strength it passed for
      // the art's own pale shallows)
      float foam = max(edge, line * 0.9) * mix(0.65, 1.0, step(0.3, bub));
      // (by night lighter than the dark water, not the day's white dimmed
      // to the very colour of the water)
      vec3 foamCol = max(vec3(0.97, 0.99, 1.0) * uTint, lit * 1.7 + vec3(0.1));
      lit = mix(lit, foamCol, clamp(foam, 0.0, 1.0) * 0.92 * uFoam);
    }
  }
  // ROM-confirmed sea rock waterline foam. The blue mask is a precomputed
  // distance to the actual submerged mesh cross-section, merged at seams.
  // This does not modify the red sea classification or green shore distance.
  if (water > 0.5 && uTerrain > 0.5 && uSeaMaskMode > 0.5 && uSeaMaskMode < 1.5 && soilWall < 0.5 && coastWall < 0.5 && uSeaStrength > 0.0) {
    float rockProx = Texel(uSeaMask, uv).b;
    if (rockProx > 0.0) {
      vec2 rw = vWorld + uSeaWorldOrigin;
      float rt = floor(uTime*20.0)/20.0;
      float rd = (1.0-rockProx)*12.0;
      float irregular = sin(rw.x*0.56+rw.y*0.36+rt*1.8)*0.65;
      float ripple = fract(rt*0.58 + 0.08*sin(rw.x*0.12+rw.y*0.1));
      float front = (1.0-smoothstep(0.4,1.65,abs(rd-(1.0+7.0*ripple)+irregular)))
                   * smoothstep(0.02,0.18,ripple)*(1.0-smoothstep(0.72,1.0,ripple));
      float rimRock = (1.0-smoothstep(0.3,2.9,rd+irregular))*(0.65+0.35*sin(rt*2.4+rw.x*0.14+rw.y*0.09));
      vec2 bubbleCell = floor((rw+wave*0.7)/2.0);
      float bubbleHash = fract(sin(dot(bubbleCell,vec2(12.9898,78.233)))*43758.5453);
      float bubblePulse = fract(rt*0.9+bubbleHash);
      float bubbles = step(0.75,bubbleHash)*smoothstep(0.0,0.2,bubblePulse)*(1.0-smoothstep(0.45,1.0,bubblePulse))
                    * (1.0-smoothstep(3.5,8.0,rd));
      float rf = clamp(max(rimRock*0.85,front*0.72)+bubbles*0.6,0.0,0.95);
      vec3 rockFoam = mix(vec3(0.89,0.97,0.96)*uTint,uSeaSkyTop,0.12);
      lit = mix(lit,rockFoam,rf);
    }
  }
  // waterfalls (vertex alpha 0.62, mesher.lua): bright streaks run down
  // the sheet, each thread of water at its own speed, whiter toward the
  // foot where it churns
  float falls = uTerrain * (step(0.605, color.a) - step(0.64, color.a));
  if (uFalls > 0.0 && falls > 0.5) {
    float colh = fract(sin(floor(vWorld.x / 2.0) * 12.9898) * 43758.5453);
    float run = fract(vWorld.y * 0.045 - uTime * (1.3 + colh * 0.9) + colh * 7.0);
    float streak = smoothstep(0.0, 0.2, run) * (1.0 - smoothstep(0.2, 0.55, run));
    float sheen = 0.5 + 0.5 * sin(vWorld.x * 0.9 + colh * 6.0);
    vec3 white = max(vec3(0.92, 0.97, 1.0) * uTint, lit * 1.5 + vec3(0.08));
    lit = mix(lit, white, streak * (0.3 + 0.35 * sheen) * uFalls);
    // (the foot: within a few px of the water, all froth)
    float foot = 1.0 - smoothstep(0.0, 10.0, vZ - uWaterLvl);
    lit = mix(lit, white, foot * (0.45 + 0.25 * sin(uTime * 5.0 + vWorld.x * 0.7)) * uFalls);
  }
  // the night sky in the water: here and there a star, twinkling and
  // trembling with the waves (the sky itself is mostly off the screen)
  if (uStars > 0.0 && water > 0.5) {
    vec2 g = floor(vWorld / 9.0);
    float hs = fract(sin(dot(g, vec2(12.9898, 78.233))) * 43758.5453);
    if (hs > 0.955) {
      vec2 cpos = (g + 0.5 + (vec2(fract(hs * 13.1), fract(hs * 7.7)) - 0.5) * 0.6) * 9.0;
      float d = length(vWorld + wave * 1.2 - cpos);
      float tw = 0.35 + 0.65 * (0.5 + 0.5 * sin(uTime * (1.5 + hs * 2.0) + hs * 60.0));
      lit += vec3(1.0, 0.97, 0.85) * (1.0 - smoothstep(0.25, 1.0, d)) * tw * uStars;
    }
  }
  vec3 rgb = mix(lit, uFog.rgb, f);
  // dark cave: everything standing outside the Flash circle is black.
  // Judged by where it stands in the world (a wall by its foot), so the
  // lit area is a clean circle on the ground with whole walls inside it.
  vec2 dd = vWorld - uDark.xy;
  rgb *= 1.0 - uDark.w * step(uDark.z * uDark.z, dot(dd, dd));
  // ...and inside it the Flash light is warm, like a torch: golden toward
  // its rim and dimming there, breathing a little
  if (uDark.w > 0.0 && uDarkWarm > 0.0) {
    float e = clamp(length(dd) / max(1.0, uDark.z), 0.0, 1.0);
    float fl = 1.0 + 0.035 * sin(uTime * 7.3) + 0.025 * sin(uTime * 13.1 + 1.7);
    vec3 warm = mix(vec3(1.06, 1.0, 0.9), vec3(1.18, 0.84, 0.52), smoothstep(0.25, 1.0, e));
    rgb *= mix(vec3(1.0), warm * (1.0 - 0.3 * smoothstep(0.55, 1.0, e)) * fl, uDarkWarm);
  }
  return vec4(rgb, c.a * alphaMul);
}
#endif
]]

local shader, shaderErr
local depthCanvas, depthFormat
local reflCanvas, reflTargets
local meshes = {}
local shadowImage
local lightImage, lightRect, whiteImage

local function send(name, ...)
  if shader:hasUniform(name) then shader:send(name, ...) end
end

function Scene.init()
  if shader ~= nil or shaderErr then return shader ~= nil end
  local ok, result = pcall(love.graphics.newShader, SHADER)
  if not ok then
    shaderErr = tostring(result)
    return false
  end
  shader = result
  return true
end

function Scene.error() return shaderErr end

local depthErr
local meshOk, meshErr

local function canvasFormats()
  local g = love.graphics
  if g.getCanvasFormats then
    local ok, f = pcall(g.getCanvasFormats, false)
    if ok and type(f) == "table" then return f end
  end
  if g.getTextureFormats then -- LOVE 12
    local ok, f = pcall(g.getTextureFormats, { canvas = true })
    if ok and type(f) == "table" then return f end
  end
  return {}
end

local function depthTarget(w, h)
  if depthCanvas and depthCanvas:getWidth() == w and depthCanvas:getHeight() == h then
    return depthCanvas
  end
  if depthCanvas then depthCanvas:release() end
  depthCanvas = nil
  local formats = canvasFormats()
  local order = { "depth24", "depth24stencil8", "depth32f", "depth16" }
  if depthFormat then table.insert(order, 1, depthFormat) end
  local lastErr
  for _, fmt in ipairs(order) do
    if formats[fmt] ~= false then
      for _, opts in ipairs({
        { format = fmt, readable = false, dpiscale = 1 },
        { format = fmt, dpiscale = 1 },
        { format = fmt },
      }) do
        local ok, c = pcall(love.graphics.newCanvas, w, h, opts)
        if ok and c then
          depthCanvas, depthFormat, depthErr = c, fmt, nil
          return c
        end
        lastErr = c
      end
    end
  end
  depthErr = "no depth buffer (" .. tostring(lastErr) .. ")"
  return nil
end

-- true, or false + a short reason + a detail the player can report
function Scene.available()
  if not Scene.init() then return false, "shader", "shader failed: " .. tostring(shaderErr) end
  if not (love.graphics.setDepthMode and love.graphics.newMesh) then
    return false, "depth", "this LOVE build has no 3D depth support"
  end
  if meshOk == nil then
    local ok, err = pcall(function()
      love.graphics.newMesh(Scene.FORMAT, 4, "triangles", "dynamic"):release()
    end)
    meshOk = ok
    if not ok then meshErr = tostring(err) end
  end
  if not meshOk then return false, "mesh", "mesh format rejected: " .. tostring(meshErr) end
  -- probe once; after that the render-sized buffer is the proof (asking
  -- for a 16x16 one every frame would throw the full-size one away)
  if depthCanvas == nil and depthFormat == nil then
    if not depthTarget(16, 16) then return false, "depth", depthErr end
  elseif depthErr and not depthCanvas then
    return false, "depth", depthErr
  end
  return true
end

-- The terrain's vertices come packed (mesher.lua: blocks of 2048 vertices,
-- 11 numbers each, no table per vertex).  Vertices first..last into `part`
-- as the tables Mesh:setVertices takes, its tables filled again rather
-- than made anew.
local PACK_BLOCK = 2048
local function unpackInto(verts, first, last, part)
  local blocks = rawget(verts, "packed")
  local n = 0
  for i = first, last do
    n = n + 1
    local t = part[n]
    if not t then t = {}; part[n] = t end
    if blocks then
      local blk = blocks[math.floor((i - 1) / PACK_BLOCK) + 1]
      local o = ((i - 1) % PACK_BLOCK) * 11
      for j = 1, 11 do t[j] = blk[o + j] end
    else
      local v = verts[i]
      for j = 1, 11 do t[j] = v[j] end
    end
  end
  for j = #part, n + 1, -1 do part[j] = nil end
  return part
end
local uploadPart = {}

-- Test52A-R: Keep already-uploaded view geometry alive across map changes.
-- Only completed views are retained; the current screen's renderer is otherwise unchanged.
local keptTerrain = setmetatable({}, { __mode = "k" })
local keptFoliage = setmetatable({}, { __mode = "k" })

-- A mesh that grows by half again whenever it runs out, so a walk across a
-- busy town does not reallocate every rebuild.
local function fill(name, verts, nv, idx, ni)
  if rawget(verts, "packed") then verts = unpackInto(verts, 1, nv, {}) end
  local m = meshes[name]
  if nv == 0 then
    if m and not keptTerrain[m.mesh] then m.count = 0 end
    return
  end
  if not m or m.capacity < nv or (m.mesh and keptTerrain[m.mesh]) then
    if m and m.mesh and not keptTerrain[m.mesh] then m.mesh:release() end
    local cap = math.max(64, math.floor(nv * 1.5))
    local mesh = love.graphics.newMesh(Scene.FORMAT, cap, "triangles", "dynamic")
    m = { mesh = mesh, capacity = cap, count = 0 }
    meshes[name] = m
  end
  m.mesh:setVertices(verts, 1, nv)
  if idx then
    m.mesh:setVertexMap(idx)
    m.mesh:setDrawRange(1, ni)
  else
    m.mesh:setVertexMap()
    m.mesh:setDrawRange(1, nv)
  end
  m.count = nv
end

local terrainPieces = nil
local cullRect = nil

-- With `tick`, the upload is done into a fresh mesh in chunks (tick may
-- yield to the next frame between them) and only swapped in when complete,
-- so the old terrain keeps drawing while the new one is uploaded.
-- (A whole map's pieces stop drawing only once the new terrain is in: they
-- were dropped at the start -- or rather meant to be: declared below this
-- function, terrainPieces here was a global, and a whole map's pieces kept
-- drawing over every view mesh after it.  Released under it by bridge.lua,
-- that was the black screen of the 1.30.1 test.)
function Scene.setTerrain(verts, idx, nv, ni, tick)
  if not tick or nv == 0 then
    terrainPieces = nil
    return fill("terrain", verts, nv, idx, ni)
  end
  local mesh = love.graphics.newMesh(Scene.FORMAT, nv, "triangles", "dynamic")
  local CHUNK = 2048
  for first = 1, nv, CHUNK do
    local last = math.min(nv, first + CHUNK - 1)
    mesh:setVertices(unpackInto(verts, first, last, uploadPart), first)
    tick()
  end
  mesh:setVertexMap(idx)
  mesh:setDrawRange(1, ni)
  local old = meshes.terrain
  meshes.terrain = { mesh = mesh, capacity = nv, count = nv }
  terrainPieces = nil
  if old and old.mesh and not keptTerrain[old.mesh] then old.mesh:release() end
end

-- A whole map built ahead (bridge.lua) is meshed in pieces, and only the
-- pieces in view are drawn: all of Route 24 every frame would cost more than
-- the rebuilds it saves.  A piece: { mesh, count, x0, y0, x1, y1 } (mesh
-- space px).  Pieces belong to the caller, who releases them.
-- (terrainPieces is declared above Scene.setTerrain)

function Scene.makePiece(verts, idx, nv, ni, tick, x0, y0, x1, y1)
  if nv == 0 then return { count = 0, x0 = x0, y0 = y0, x1 = x1, y1 = y1 } end
  local mesh = love.graphics.newMesh(Scene.FORMAT, nv, "triangles", "static")
  local CHUNK = 2048
  for first = 1, nv, CHUNK do
    local last = math.min(nv, first + CHUNK - 1)
    mesh:setVertices(unpackInto(verts, first, last, uploadPart), first)
    if tick then tick() end
  end
  mesh:setVertexMap(idx)
  mesh:setDrawRange(1, ni)
  return { mesh = mesh, count = ni, x0 = x0, y0 = y0, x1 = x1, y1 = y1 }
end

function Scene.releasePieces(pieces)
  for _, pc in ipairs(pieces or {}) do
    if pc.mesh then pc.mesh:release(); pc.mesh = nil end
  end
end

-- draw these pieces as the terrain (nil: the single terrain mesh again)
function Scene.setTerrainPieces(pieces)
  terrainPieces = pieces
end

-- TEST52A: models are genuine user-supplied GLBs. We read their embedded PNG
-- textures (all approved GLBs consist of crossed alpha planes) and draw the
-- same 3-plane geometry using LÖVE meshes in the terrain's own 3D renderer.
-- Thus there is no external GLTF dependency or game-core modification.
local foliageRead, foliageTextures, foliageMeshes = nil, {}, {}
local FOLIAGE_FILES = {
  oakLab = "interiors/oak_lab.jpg",
  oakLabShelf = "interiors/bookshelf.png",
  landmark="foliage_models/landmark_palette.png",
  cutTree="foliage_models/cutTree.png",
  portPillar="foliage_models/portPillar.png",
  pokemonStatue="foliage_models/pokemonStatue.png",
  fountainStone="foliage_models/FOUNTAIN.glb",
  fountainWater="foliage_models/FOUNTAIN.glb",
  fountainJet="foliage_models/FOUNTAIN.glb",
  tallGrass = "foliage_models/TALL_GRASS.glb",
  hedge = "foliage_models/HEDGE.glb",
  fence = "foliage_models/FENCES.glb",
  woodenDeck = "foliage_models/WOODEN_DECK.glb",
  landrock1 = "foliage_models/landrock1.glb",
  landrock2 = "foliage_models/landrock2.glb",
  rock1 = "foliage_models/rock1.glb",
  rock2 = "foliage_models/rock2.glb",
  strengthBoulder = "foliage_models/landrock1.glb",
  rockSmash = "foliage_models/landrock1.glb",
  flower = "foliage_models/flower.glb",
  sign = "foliage_models/SIGNPOST.glb",
  bush = "foliage_models/BUSH.glb",
  tree = "foliage_models/TREE1(1).glb",
  forest = "foliage_models/VIRIDIAN FOREST TREE.glb",
  streetlight = "foliage_models/streetlight.glb",
  coastalMetal = "foliage_models/COASTAL_METAL.glb",
  streetlightL = "foliage_models/COASTAL_METAL.glb",
  streetlightR = "foliage_models/COASTAL_METAL.glb",
  streetlightBulbL = "foliage_models/COASTAL_METAL.glb",
  streetlightBulbR = "foliage_models/COASTAL_METAL.glb",

}
for id,path in pairs(Buildings.textures) do FOLIAGE_FILES["buildingTex"..id]=path end
-- Pixel-world units, shared with Test52: 16 units per FireRed tile.
-- TEST52A 1.5x: bush and both tree models enlarge about their grounded footpoint.
-- Width and height only; original collision data is not scaled.
local FOLIAGE_SCALE = 1.5
local FOLIAGE_SIZES = {
  sign = {9.82483636, 9.43826251},
  bush = { 16 * FOLIAGE_SCALE, 12 * FOLIAGE_SCALE }, -- approved BUSH GLB, now 1.5x too
  tree = { 30 * FOLIAGE_SCALE, 31 * FOLIAGE_SCALE },
  forest = { 31 * FOLIAGE_SCALE, 34 * FOLIAGE_SCALE },
}
function Scene.setFoliageReader(fn)
  foliageRead = fn
end
local ledgeSoil, ledgeSoilAttempted
local function ledgeSoilImage()
  if ledgeSoilAttempted or not foliageRead then return ledgeSoil end
  ledgeSoilAttempted = true
  local ok, image = pcall(function()
    local raw = assert(foliageRead("mountain/ledge_soil.png"))
    local tex = love.graphics.newImage(love.filesystem.newFileData(raw, "ledge_soil.png"))
    tex:setFilter("linear", "linear")
    tex:setWrap("repeat", "repeat")
    return tex
  end)
  if ok then ledgeSoil = image end
  return ledgeSoil
end
local function isLandRock(kind)
  return kind == "landrock1" or kind == "landrock2"
end
local function foliageImage(kind)
  if foliageTextures[kind] then return foliageTextures[kind] end
  if not foliageRead then return nil end
  -- Share the imported mountain's exact rock atlas, not the gray GLB textures.
  -- Land-rock UVs below are confined to the upper-left rock quadrant.
  if isLandRock(kind) then
    local tex = foliageTextures.landRockAtlas
    if not tex then
      local ok, img = pcall(function()
        local raw = assert(foliageRead("mountain/atlas.png"))
        local t = love.graphics.newImage(love.filesystem.newFileData(raw,"land_rock_mountain_atlas.png"))
        t:setFilter("linear", "linear")
        t:setWrap("clamp", "clamp")
        return t
      end)
      if not ok then return nil end
      tex = img
      foliageTextures.landRockAtlas = tex
    end
    return tex
  end
  local ok, texture = pcall(function()
    local raw = foliageRead(FOLIAGE_FILES[kind])
    if kind == "oakLab" or kind == "oakLabShelf" then
      if type(raw) ~= "string" then return nil end
      local image = love.graphics.newImage(love.filesystem.newFileData(raw, kind=="oakLab" and "oak_lab.jpg" or "bookshelf.png"))
      image:setFilter("linear", "linear")
      image:setWrap("clamp", "clamp")
      return image
    end
    if type(raw) ~= "string" then return nil end
    -- glTF 2 binary: the approved GLBs embed their PNG in the BIN chunk.
    local start = raw:find("\137PNG\r\n\26\n", 1, true)
    if not start then return nil end
    local finish = raw:find("IEND", start, true)
    if not finish then return nil end
    local png = raw:sub(start, finish + 7) -- 4-byte IEND type + 4-byte CRC
    local fd = love.filesystem.newFileData(png, kind .. ".png")
    local image = love.graphics.newImage(fd)
    if kind=="oakLab" then
      image:setFilter("linear", "linear"); image:setWrap("clamp", "clamp")
    elseif kind:sub(1,11)=="buildingTex" then
      image:setFilter("linear", "linear")
      image:setWrap("repeat", "repeat")
    elseif kind:sub(1,8)=="fountain" or kind == "tallGrass" or kind == "hedge" or kind == "fence" or kind == "woodenDeck" then
      image:setFilter("linear", "linear")
      image:setWrap("clamp", "clamp")
    else image:setFilter("nearest", "nearest") end
    return image
  end)
  if ok and texture then foliageTextures[kind] = texture; return texture end
  return nil
end
-- Packed copy of the supplied editable GLB. Single texture, single GPU batch.
-- Geometry is in native pixel coordinates, UVs address the external compact painted texture.
local function appendLabPart(batches,owner,tick,kind,path)
  if not foliageRead or not foliageImage(kind) then return false end
  local raw=foliageRead(path)
  if type(raw)~='string' or #raw<4 then return false end
  local function word(k) local a,b=raw:byte(k,k+1);return a+b*256 end
  local function signed(k) local v=word(k);return v>=32768 and v-65536 or v end
  local nv,ni=word(1),word(3)
  if nv<3 or ni<3 or ni%3~=0 or #raw~=4+nv*10+ni*2 then return false end
  local vertices,indices={},{};local k=5
  for i=1,nv do
    vertices[i]={signed(k)/32,signed(k+2)/32,signed(k+4)/32,signed(k+6)/16384,signed(k+8)/16384,0,0,1,1,1,1}
    k=k+10;if tick and i%512==0 then tick() end
  end
  for i=1,ni do local j=word(k);if j<1 or j>nv then return false end;indices[i]=j;k=k+2 end
  local mesh=love.graphics.newMesh(Scene.FORMAT,vertices,'triangles','static')
  mesh:setVertexMap(indices)
  batches[#batches+1]={kind=kind,owner=tostring(owner),mesh=mesh,x0=0,y0=0,x1=208,y1=224}
  if tick then tick() end
  return true,nv,ni/3
end
function Scene.appendOakLab(batches,owner,tick)
  local parts={}
  local ok,nv,nt=appendLabPart(parts,owner,tick,'oakLab','interiors/oak_lab.bin')
  if not ok then return false end
  local yes,sv,st=appendLabPart(parts,owner,tick,'oakLabShelf','interiors/oak_lab_shelves.bin')
  if not yes then for _,b in ipairs(parts) do b.mesh:release() end;return false end
  for _,b in ipairs(parts) do batches[#batches+1]=b end
  return true,nv+sv,nt+st
end
local function releaseFoliage()
  for _, batch in ipairs(foliageMeshes) do
    if batch.mesh and not keptFoliage[batch.mesh] then batch.mesh:release() end
  end
  foliageMeshes = {}
end
-- New user sign mesh: real GLB node scale; textured front faces map south.
local SIGN_VERTICES = {{4.91241818,1.60191299,4.24138864,0.119999997,0.699999988},{4.91241818,1.60191299,4.24138864,0.119999997,0.699999988},{4.91241818,1.60191299,4.24138864,0,0.453487992},{4.33458656,1.60191299,3.70837636,0.119999997,0.699999988},{4.33458656,1.60191299,3.70837636,0.119999997,0.699999988},{4.33458656,1.60191299,3.70837636,0.058823999,0.5},{4.33458656,1.60191299,9.43826251,0.119999997,0.699999988},{4.33458656,1.60191299,9.43826251,0.058823999,0},{4.33458656,1.60191299,9.43826251,0.119999997,0.699999988},{4.91241818,1.60191299,8.90524989,0.119999997,0.699999988},{4.91241818,1.60191299,8.90524989,0.119999997,0.699999988},{4.91241818,1.60191299,8.90524989,0,0.0465120077},{-4.91241818,1.60191299,8.90524989,1,0.0465120077},{-4.91241818,1.60191299,8.90524989,0.119999997,0.699999988},{-4.91241818,1.60191299,8.90524989,0.119999997,0.699999988},{4.33458656,-1.60191299,3.70837636,0.119999997,0.699999988},{4.33458656,-1.60191299,3.70837636,0.119999997,0.699999988},{4.33458656,-1.60191299,3.70837636,0.158907443,0.669783533},{-4.33437426,1.60191299,3.70837636,0.119999997,0.699999988},{-4.33437426,1.60191299,3.70837636,0.941175997,0.5},{-4.33437426,1.60191299,3.70837636,0.119999997,0.699999988},{-4.91241818,1.60191299,4.24138864,1,0.453487992},{-4.91241818,1.60191299,4.24138864,0.119999997,0.699999988},{-4.91241818,1.60191299,4.24138864,0.119999997,0.699999988},{-4.33437426,1.60191299,9.43826251,0.941175997,0},{-4.33437426,1.60191299,9.43826251,0.119999997,0.699999988},{-4.33437426,1.60191299,9.43826251,0.119999997,0.699999988},{4.91241818,-1.60191299,4.24138864,0.119999997,0.699999988},{4.91241818,-1.60191299,4.24138864,0.119999997,0.699999988},{4.91241818,-1.60191299,4.24138864,0.158907443,0.669783533},{4.91241818,-1.60191299,8.90524989,0.119999997,0.699999988},{4.91241818,-1.60191299,8.90524989,0.119999997,0.699999988},{4.91241818,-1.60191299,8.90524989,0.158907443,0.669783533},{-4.33437426,-1.60191299,3.70837636,0.119999997,0.699999988},{-4.33437426,-1.60191299,3.70837636,0.158907443,0.669783533},{-4.33437426,-1.60191299,3.70837636,0.119999997,0.699999988},{-4.91241818,-1.60191299,4.24138864,0.158907443,0.669783533},{-4.91241818,-1.60191299,4.24138864,0.119999997,0.699999988},{-4.91241818,-1.60191299,4.24138864,0.119999997,0.699999988},{-4.91241818,-1.60191299,8.90524989,0.158907443,0.669783533},{-4.91241818,-1.60191299,8.90524989,0.119999997,0.699999988},{-4.91241818,-1.60191299,8.90524989,0.119999997,0.699999988},{-4.33437426,-1.60191299,9.43826251,0.158907443,0.669783533},{-4.33437426,-1.60191299,9.43826251,0.119999997,0.699999988},{-4.33437426,-1.60191299,9.43826251,0.119999997,0.699999988},{4.33458656,-1.60191299,9.43826251,0.119999997,0.699999988},{4.33458656,-1.60191299,9.43826251,0.158907443,0.669783533},{4.33458656,-1.60191299,9.43826251,0.119999997,0.699999988},{1.28629687,1.06719649,0,0.49000001,0.980000019},{1.28629687,1.06719649,0,0.25999999,0.519999981},{1.28629687,1.06719649,0,0.25999999,0.980000019},{1.28629687,-1.06760314,0,0.25999999,0.980000019},{1.28629687,-1.06760314,0,0.25999999,0.980000019},{1.28629687,-1.06760314,0,0.49000001,0.980000019},{1.28629687,1.06719649,5.43612559,0.49000001,0.519999981},{1.28629687,1.06719649,5.43612559,0.25999999,0.519999981},{1.28629687,1.06719649,5.43612559,0.25999999,0.980000019},{-1.65793384,1.06719649,0,0.49000001,0.519999981},{-1.65793384,1.06719649,0,0.49000001,0.980000019},{-1.65793384,1.06719649,0,0.25999999,0.980000019},{-1.65793384,1.06719649,5.43612559,0.49000001,0.519999981},{-1.65793384,1.06719649,5.43612559,0.49000001,0.980000019},{-1.65793384,1.06719649,5.43612559,0.25999999,0.519999981},{-1.65793384,-1.06760314,0,0.49000001,0.980000019},{-1.65793384,-1.06760314,0,0.25999999,0.980000019},{-1.65793384,-1.06760314,0,0.49000001,0.980000019},{-1.65793384,-1.06760314,5.43612559,0.25999999,0.519999981},{-1.65793384,-1.06760314,5.43612559,0.49000001,0.519999981},{-1.65793384,-1.06760314,5.43612559,0.49000001,0.519999981},{1.28629687,-1.06760314,5.43612559,0.25999999,0.519999981},{1.28629687,-1.06760314,5.43612559,0.49000001,0.519999981},{1.28629687,-1.06760314,5.43612559,0.25999999,0.519999981}}
local SIGN_INDICES = {3,6,20,10,31,28,10,28,1,3,25,8,3,8,12,32,11,7,32,7,46,3,22,13,3,13,25,3,20,22,33,18,30,33,37,35,33,35,18,33,40,37,33,43,40,33,47,43,26,44,48,26,48,9,45,27,14,45,14,41,24,39,42,24,42,15,38,23,21,38,21,36,34,19,5,34,5,17,2,29,16,2,16,4,55,70,52,55,52,49,53,64,58,53,58,50,61,56,51,61,51,59,69,63,60,69,60,66,71,67,65,71,65,54,57,62,68,57,68,72}
local function obstructionSpan(v,first,last,key,start,count)
  local b={key=key,start=start,count=count,lo={math.huge,math.huge,math.huge},hi={-math.huge,-math.huge,-math.huge}}
  for i=first,last do local q=v[i];for a=1,3 do b.lo[a]=math.min(b.lo[a],q[a]);b.hi[a]=math.max(b.hi[a],q[a]) end end
  return b
end
function Scene.buildFoliage(instances, tick)
  -- Cache only the current view / current prebuilt whole map. In particular,
  -- no per-frame newMesh, no full-Kanto GPU allocation every camera turn.
  local result = {}
  if not instances or #instances == 0 then return result end
  local chunks = {}
  for _, item in ipairs(instances) do
    if tick then tick() end
    local t = item.type
    -- Never silently omit the GLB mesh when the map prebuild happens before
    -- the graphics texture has been initialized. Texture load retries at
    -- draw time; meshes and geometry must not depend on the load order.
    if FOLIAGE_FILES[t] then
      -- A mesh per 256x256 region makes the scene's normal cull rectangle
      -- apply to foliage as well; only the nearby assets are drawn.
      local ix, iy = math.floor(item.x / 256), math.floor(item.y / 256)
      local key = t .. ":" .. tostring(item.owner) .. ":" .. ix .. ":" .. iy
      if item.liveKey then key = key .. ":" .. tostring(item.liveKey) end
      local bucket = chunks[key]
      if not bucket then
        bucket = { kind = t, owner = item.owner, liveKey = item.liveKey, x0 = item.x0 or (ix * 256 - 48), y0 = item.y0 or (iy * 256 - 48),
          x1 = item.x1 or (ix * 256 + 304), y1 = item.y1 or (iy * 256 + 304), v = {}, indices = {} }
        chunks[key] = bucket
      end
      local v, indices, dim = bucket.v, bucket.indices, FOLIAGE_SIZES[t]
      local beforeV,beforeI=#v,#indices
      local w, h = dim and dim[1] or 0, dim and dim[2] or 0
      -- Rotate the whole crossed-plane tree about its original vertical axis.
      -- The owner-local footprint seed survives map rebasing and rebuilds.
      -- A 60-degree interval covers all distinct orientations of three
      -- double-sided planes. No global RNG, per-frame updates or extra meshes.
      local yaw = 0
      if t == "tree" or t == "forest" then
        local seed = item.rotationSeed or (t .. ":" .. tostring(item.owner)
          .. ":" .. tostring(item.x) .. ":" .. tostring(item.y))
        local hash, prime = 1, 2147483647
        for i = 1, #seed do hash = (hash * 131 + seed:byte(i)) % prime end
        hash = (hash * 48271) % prime
        hash = (hash * 48271) % prime
        yaw = (hash / prime) * (math.pi / 3)
      end
      -- Three double-sided vertical planes, 60 degrees apart, meet at the
      -- foot of the original tree. Texture applies equally to each plane.
      if (t == "hedge" and Hedge.models[item.mid]) or (t == "fence" and Fence.models[item.fenceKey]) then
        local model = t == "hedge" and Hedge.models[item.mid] or Fence.models[item.fenceKey]
        local base = #v
        local zc = item.corners
        for _,q in ipairs(model.v) do
          local z = item.z
          -- Use exactly the terrain's two triangles, including shared seam corners.
          if zc then
            local u, vv = (q[1]+8)/16, (q[2]+8)/16
            if u >= vv then z = zc[1]*(1-u)+zc[2]*(u-vv)+zc[3]*vv
            else z = zc[1]*(1-vv)+zc[3]*u+zc[4]*(vv-u) end
          end
          v[#v+1]={item.x+q[1],item.y+q[2],z+q[3],q[4],q[5],0,0,1,1,1,1}
        end
        for _,i in ipairs(model.i) do indices[#indices+1]=base+i end
      elseif t == "coastalMetal" or Coast.models[t] then
        local model=Coast.models[item.metalKey or t]
        if model then
          local base=#v
          for _,q in ipairs(model.v) do
            local z=item.z;local zc=item.corners
            if zc then
              local u,vv=(q[1]+8)/16,(q[2]+8)/16
              if u>=vv then z=zc[1]*(1-u)+zc[2]*(u-vv)+zc[3]*vv else z=zc[1]*(1-vv)+zc[3]*u+zc[4]*(vv-u) end
            end
            v[#v+1]={item.x+q[1],item.y+q[2],z+q[3],q[4],q[5],0,0,1,1,1,1}
          end
          for _,i in ipairs(model.i) do indices[#indices+1]=base+i end
        end
      elseif t == "woodenDeck" and Deck.models[item.deckKey] then
        local model=Deck.models[item.deckKey]
        local base=#v
        local zc=item.corners
        for _,q in ipairs(model.v) do
          local u,vv=(q[1]+8)/16,(q[2]+8)/16
          local z=item.z
          if zc then
            if u>=vv then z=zc[1]*(1-u)+zc[2]*(u-vv)+zc[3]*vv
            else z=zc[1]*(1-vv)+zc[3]*u+zc[4]*(vv-u) end
          end
          v[#v+1]={item.x+q[1],item.y+q[2],(item.openDeck and q[3] <= -5.9 and math.min(z+q[3], (item.seaLevel or -6)-4) or z+q[3]),q[4],q[5],0,0,1,1,1,1}
        end
        for _,i in ipairs(model.i) do indices[#indices+1]=base+i end
      elseif t == "tallGrass" then
        local model=Grass.model; local base=#v; local zc=item.corners
        -- Deterministic variation, no random allocation or dynamic meshes.
        local phase=((math.floor(item.x/16)*13+math.floor(item.y/16)*7)%11-5)*0.035
        local ca,sa=math.cos(phase),math.sin(phase)
        local size=0.92+((math.floor(item.x/16)*17+math.floor(item.y/16)*11)%7)*0.022
        for _,q in ipairs(model.v) do
          local dx,dy=(q[1]*ca-q[2]*sa)*size,(q[1]*sa+q[2]*ca)*size
          local z=item.z
          if zc then
            local u,vv=(dx+8)/16,(dy+8)/16
            if u>=vv then z=zc[1]*(1-u)+zc[2]*(u-vv)+zc[3]*vv
            else z=zc[1]*(1-vv)+zc[3]*u+zc[4]*(vv-u) end
          end
          local tint=item.groundTint or {0.49,0.70,0.31}
          local tip=math.max(0,math.min(1,q[3]/13))
          local shade=1.0+0.12*tip
          v[#v+1]={item.x+dx,item.y+dy,z+q[3],q[4],q[5],0,0,math.min(1,tint[1]*shade),math.min(1,tint[2]*shade),math.min(1,tint[3]*shade),1}
        end
        for _,i in ipairs(model.i) do indices[#indices+1]=base+i end
      elseif Extra.models[t] then
        local model=Extra.models[t]
        local base=#v
        local land = isLandRock(t)
        local scale = (land and 1.5 or 1) * (item.scale or 1)
        for _,q in ipairs(model.v) do
          local u, vv = q[4], q[5]
          if land then
            -- 256px atlas; rock quadrant is 128px square. Half-texel inset
            -- avoids sampling the adjacent grass/wood material at UV edges.
            u = (0.5 + math.max(0,math.min(1,u))*127)/256
            vv = (0.5 + math.max(0,math.min(1,vv))*127)/256
          end
          v[#v+1]={item.x+q[1]*scale,item.y+q[2]*scale,item.z+q[3]*scale,u,vv,0,0,1,1,1,1}
        end
        for _,i in ipairs(model.i) do indices[#indices+1]=base+i end
      elseif t == "sign" then
        local base=#v
        for _,q in ipairs(SIGN_VERTICES) do v[#v+1]={item.x+q[1],item.y+q[2],item.z+q[3],q[4],q[5],0,0,1,1,1,1} end
        for _,i in ipairs(SIGN_INDICES) do indices[#indices+1]=base+i end
      else
      w,h=w*(item.scale or 1),h*(item.scale or 1)
      for plane = 0, 2 do
        local a = yaw + plane * math.pi / 3
        local dx, dy = math.cos(a) * w / 2, math.sin(a) * w / 2
        local base = #v
        v[base + 1] = { item.x - dx, item.y - dy, item.z, 0, 1, 0, 0, 1, 1, 1, 1 }
        v[base + 2] = { item.x + dx, item.y + dy, item.z, 1, 1, 0, 0, 1, 1, 1, 1 }
        v[base + 3] = { item.x + dx, item.y + dy, item.z + h, 1, 0, 0, 0, 1, 1, 1, 1 }
        v[base + 4] = { item.x - dx, item.y - dy, item.z + h, 0, 0, 0, 0, 1, 1, 1, 1 }
        indices[#indices + 1], indices[#indices + 2], indices[#indices + 3] = base + 1, base + 2, base + 3
        indices[#indices + 1], indices[#indices + 2], indices[#indices + 3] = base + 1, base + 3, base + 4
      end
      end
      if #indices>beforeI and (t=='tree' or t=='forest' or t=='bush' or t=='hedge' or t=='fence' or t=='sign' or isLandRock(t)) then
        bucket.obstructions=bucket.obstructions or {}
        bucket.obstructions[#bucket.obstructions+1]=obstructionSpan(v,beforeV+1,#v,'fol:'..tostring(item.owner)..':'..t..':'..tostring(item.x)..':'..tostring(item.y),beforeI+1,#indices-beforeI)
      end
    end
  end
  for _, batch in pairs(chunks) do
    if #batch.v > 0 then
      local mesh = love.graphics.newMesh(Scene.FORMAT, batch.v, "triangles", "static")
      mesh:setVertexMap(batch.indices)
      batch.v, batch.indices = nil, nil
      batch.mesh = mesh
      result[#result + 1] = batch
      if tick then tick() end
    end
  end
  for _,b in ipairs(Atmosphere.lamps(instances,Scene.FORMAT)) do result[#result+1]=b end
  return result
end
-- Outdoor buildings: packed local positions, original UVs, one rigid height per footprint.
-- Each texture is loaded only once; these static batches share persistent map ownership.
function Scene.appendBuildings(batches,name,grid,owner,surface,tick)
  local shiftX,shiftY=0,0
  if name=="SaffronCity" then name="SaffronCity_Connection";shiftX,shiftY=160,112 end
  local parts=Buildings.maps[name]
  if not parts or not foliageRead then return end
  local elevations={}
  local function ground(id)
    if elevations[id]~=nil then return elevations[id] end
    local pts=assert(Buildings.anchors[id]);local total,n=0,0
    for _,p in ipairs(pts) do
      local z=surface(grid,p[1]+shiftX,p[2]+shiftY)
      if type(z)=="number" then total=total+z;n=n+1 end
    end
    local z=n>0 and total/n or 0;elevations[id]=z;return z
  end
  local function word(data,k)
    local a,b=data:byte(k,k+1);assert(b,"truncated building mesh");return a+b*256
  end
  local function signed(data,k)
    local v=word(data,k);return v>=32768 and v-65536 or v
  end
  for _,p in ipairs(parts) do
    local data=assert(foliageRead(p[1]),"missing building mesh")
    local nv,ni=word(data,1),word(data,3)
    assert(nv>0 and ni>0 and ni%3==0 and #data==4+nv*12+ni*2,"bad building mesh")
    local v,idx,ids,rawV={},{},{},{};local k=5
    local objectIds={};local cursor=0
    for id,count in (Buildings.occlusion and Buildings.occlusion[p[1]] or ''):gmatch('(%d+):(%d+)') do
      for j=1,tonumber(count) do cursor=cursor+1;objectIds[cursor]=tonumber(id) end
    end
    for i=1,nv do
      local x,y,z=signed(data,k)/16,signed(data,k+2)/16,signed(data,k+4)/32
      local u,vv=signed(data,k+6)/4096,signed(data,k+8)/4096
      local id=word(data,k+10)
      rawV[i]={x,y,z,u,vv,id}
      v[i]={x+shiftX+(p[7] or 0),y+shiftY+(p[8] or 0),z+ground(p[9] or id),u,vv,0,0,1,1,1,1};ids[i]=p[9] and (20000+p[9]) or objectIds[i] or id;k=k+12
      if tick and i%512==0 then tick() end
    end
    for i=1,ni do idx[i]=word(data,k);k=k+2 end
    -- In the shared house atlas, slot (2,0) is the teal glass material.
    -- Other teal slots include Blue's roof and signs.  Restrict to the
    -- known glass UV island AND near-vertical triangles; never roofs.
    local glassAtlas=({[1]=true,[3]=true,[15]=true,[17]=true,[18]=true})[p[2]]
    local opaque,glass,doors={},{},{}
    local function glassFace(a,b,c)
      if not glassAtlas then return false end
      local function pane(q) return q[4]>=0.249 and q[4]<=0.376 and q[5]>=-0.001 and q[5]<=0.251 end
      if not (pane(a) and pane(b) and pane(c)) then return false end
      local u=(a[4]+b[4]+c[4])/3; local w=(a[5]+b[5]+c[5])/3
      if u<=0.25 or u>=0.375 or w<=0 or w>=0.25 then return false end
      local x,y,z=b[1]-a[1],b[2]-a[2],b[3]-a[3]
      local X,Y,Z=c[1]-a[1],c[2]-a[2],c[3]-a[3]
      local nx,ny,nz=y*Z-z*Y,z*X-x*Z,x*Y-y*X
      local len=nx*nx+ny*ny+nz*nz
      return len>0.000025 and nz*nz<len*0.04
    end
    local function doorFace(a,b,c)
      if not (({[1]=true,[3]=true,[4]=true,[15]=true,[17]=true,[18]=true})[p[2]]) then return false end
      local u=(a[4]+b[4]+c[4])/3;local vv=(a[5]+b[5]+c[5])/3
      -- Shared entrance panes use atlas cell (0,0) or (2,0). No roof, sign or frame.
      if not (vv>0 and vv<.25 and ((u>0 and u<.125) or (u>.25 and u<.375 and p[2]~=4))) then return false end
      local slot=math.floor(u*8)
      for _,q in ipairs({a,b,c}) do if q[4]<slot/8-.001 or q[4]>(slot+1)/8+.001 or q[5]<-.001 or q[5]>.251 then return false end end
      local lo=math.min(a[3],b[3],c[3]);local hi=math.max(a[3],b[3],c[3])
      if lo>5 or hi>35 or hi-lo<10 then return false end
      local x,y,z=b[1]-a[1],b[2]-a[2],b[3]-a[3];local X,Y,Z=c[1]-a[1],c[2]-a[2],c[3]-a[3]
      local nx,ny,nz=y*Z-z*Y,z*X-x*Z,x*Y-y*X;local len=nx*nx+ny*ny+nz*nz
      if len<.000025 or nz*nz>=len*.04 then return false end
      local ax,ay=(a[1]+b[1]+c[1])/3+(p[7] or 0),(a[2]+b[2]+c[2])/3+(p[8] or 0)
      for _,pt in ipairs(Buildings.anchors[p[9] or a[6]] or {}) do
        if math.abs(ax-pt[1])<=18 and math.abs(ay-pt[2])<=12 then return true end
      end
      return false
    end
    for j=1,#idx,3 do
      local a,b,c=idx[j],idx[j+1],idx[j+2]
      local out=doorFace(rawV[a],rawV[b],rawV[c]) and doors or (glassFace(v[a],v[b],v[c]) and glass or opaque)
      out[#out+1]=a;out[#out+1]=b;out[#out+1]=c
      if tick and j%1536==1 then tick() end
    end
    local function batch(indices,window)
      if #indices==0 then return end
      local grouped,order={},{}
      for j=1,#indices,3 do
        local id=ids[indices[j]];if not grouped[id] then grouped[id]={};order[#order+1]=id end
        local q=grouped[id];q[#q+1]=indices[j];q[#q+1]=indices[j+1];q[#q+1]=indices[j+2]
      end
      local spans={};indices={}
      for _,id in ipairs(order) do
        local q=grouped[id];local start=#indices+1
        local b={key='building:'..tostring(owner)..':'..id,start=start,count=#q,lo={math.huge,math.huge,math.huge},hi={-math.huge,-math.huge,-math.huge}}
        for _,i in ipairs(q) do indices[#indices+1]=i;for a=1,3 do b.lo[a]=math.min(b.lo[a],v[i][a]);b.hi[a]=math.max(b.hi[a],v[i][a]) end end
        spans[#spans+1]=b
      end
      local vertices,remap={},{}
      for j,i in ipairs(indices) do
        local k=remap[i];if not k then k=#vertices+1;vertices[k]=v[i];remap[i]=k end
        indices[j]=k
      end
      local mesh=love.graphics.newMesh(Scene.FORMAT,vertices,"triangles","static")
      mesh:setVertexMap(indices)
      batches[#batches+1]={kind="buildingTex"..p[2],windowGlass=window==1,blueDoor=window==2,owner=tostring(owner),mesh=mesh,obstructions=spans,x0=p[3]+shiftX,y0=p[4]+shiftY,x1=p[5]+shiftX,y1=p[6]+shiftY}
      if tick then tick() end
    end
    batch(opaque,0);batch(glass,1);batch(doors,2)
  end
end
-- Route 17 inner guardrails: each point follows the same terrain surface
-- as the existing metal fences. The new mesh is decorative only.
function Scene.appendCyclingRails(batches,paths,grid,owner,surface,tick)
  local chunks={}
  local function box(x0,y0,z0,x1,y1,z1,half,height,shade)
    local dx,dy=x1-x0,y1-y0;local len=math.sqrt(dx*dx+dy*dy)
    if len<0.01 then return end
    local ox,oy=-dy/len*half,dx/len*half
    local key=math.floor((y0+y1)*0.5/256)
    local b=chunks[key]
    if not b then b={v={},i={},x0=math.huge,y0=math.huge,x1=-math.huge,y1=-math.huge};chunks[key]=b end
    local pts={{x0+ox,y0+oy,z0},{x0-ox,y0-oy,z0},{x1-ox,y1-oy,z1},{x1+ox,y1+oy,z1},
      {x0+ox,y0+oy,z0+height},{x0-ox,y0-oy,z0+height},{x1-ox,y1-oy,z1+height},{x1+ox,y1+oy,z1+height}}
    local n=#b.v
    for j,q in ipairs(pts) do
      b.v[n+j]={q[1],q[2],q[3],0.1875,0.5,0,0,shade,shade,shade,1}
      b.x0=math.min(b.x0,q[1]);b.x1=math.max(b.x1,q[1]);b.y0=math.min(b.y0,q[2]);b.y1=math.max(b.y1,q[2])
    end
    for _,j in ipairs({1,4,3,1,3,2,5,6,7,5,7,8,1,2,6,1,6,5,2,3,7,2,7,6,3,4,8,3,8,7,4,1,5,4,5,8}) do b.i[#b.i+1]=n+j end
  end
  for _,path in ipairs(paths) do
    local points={}
    for i,a in ipairs(path) do
      local b=path[i%#path+1];local dx,dy=b[1]-a[1],b[2]-a[2]
      local n=math.max(1,math.ceil(math.sqrt(dx*dx+dy*dy)/12))
      for j=0,n-1 do
        local x,y=a[1]+dx*j/n,a[2]+dy*j/n
        local z=surface(grid,x,y)
        points[#points+1]={x,y,z}
      end
    end
    for i,a in ipairs(points) do
      local b=points[i%#points+1]
      if a[3] and a[3]>(grid.seaLevel or -6)+0.1 then
        box(a[1]-0.6,a[2],a[3]-0.15,a[1]+0.6,a[2],a[3]-0.15,0.60,9.0,0.86)
        if b[3] and b[3]>(grid.seaLevel or -6)+0.1 then
          for _,h in ipairs({3.2,7.4}) do box(a[1],a[2],a[3]+h,b[1],b[2],b[3]+h,0.43,0.72,0.96) end
        end
      end
      if tick then tick() end
    end
  end
  for _,b in pairs(chunks) do
    local mesh=love.graphics.newMesh(Scene.FORMAT,b.v,'triangles','static');mesh:setVertexMap(b.i)
    batches[#batches+1]={kind='coastalMetal',owner=tostring(owner),mesh=mesh,x0=b.x0,y0=b.y0,x1=b.x1,y1=b.y1}
    if tick then tick() end
  end
end
function Scene.cutTreeReady() return foliageImage("cutTree")~=nil end
function Scene.appendLandmark(batches,key,x,y,z,owner,liveKey,quarterTurn,scale)
  local model=Landmarks.models[key];local v={};scale=scale or 1
  local x0,y0,x1,y1=math.huge,math.huge,-math.huge,-math.huge
  for _,q in ipairs(model.v) do
    local a,b=x+scale*(quarterTurn and -q[2] or q[1]),y+scale*(quarterTurn and q[1] or q[2]);x0,y0=math.min(x0,a),math.min(y0,b);x1,y1=math.max(x1,a),math.max(y1,b)
    v[#v+1]={a,b,z+scale*q[3],q[4],q[5],0,0,1,1,1,1}
  end
  local function append(indices,window)
    if #indices==0 then return end
    local mesh=love.graphics.newMesh(Scene.FORMAT,v,'triangles','static');mesh:setVertexMap(indices)
    batches[#batches+1]={kind=(key=='cutTree' or key=='portPillar' or key=='pokemonStatue') and key or 'landmark',landmark=key,windowGlass=window,liveKey=liveKey,owner=tostring(owner),mesh=mesh,x0=x0,y0=y0,x1=x1,y1=y1}
  end
  if key=='ship' then
    -- The original palette is shared by many landmarks. Select only this
    -- ship's window/porthole triangles; exclude the black funnel caps.
    local opaque,windows={},{}
    local function pane(q)
      return q[5]==0.03125 and (q[4]==0.15625 or (q[4]==0.03125 and q[3]>=3 and q[3]<=24))
    end
    for j=1,#model.i,3 do
      local a,b,c=model.i[j],model.i[j+1],model.i[j+2]
      local dest=(pane(model.v[a]) and pane(model.v[b]) and pane(model.v[c])) and windows or opaque
      dest[#dest+1]=a;dest[#dest+1]=b;dest[#dest+1]=c
    end
    append(opaque,false);append(windows,true)
  else append(model.i,false) end
end
function Scene.useFoliage(batches, keep)
  if foliageMeshes == batches then return end
  releaseFoliage()
  foliageMeshes = batches or {}
  if keep then
    for _, batch in ipairs(foliageMeshes) do keptFoliage[batch.mesh] = true end
  end
end
function Scene.releaseFoliageBatches(batches)
  for _, batch in ipairs(batches or {}) do
    keptFoliage[batch.mesh] = nil
    if foliageMeshes ~= batches then batch.mesh:release() end
  end
end
function Scene.setFoliage(instances)
  Scene.useFoliage(Scene.buildFoliage(instances))
end
local activeObstruction
local function rayBox(o,d,b,sx,sy)
  local lo,hi=0,1;local shift={sx,sy,0}
  for a=1,3 do
    local low,high=b.lo[a]+shift[a]-.06,b.hi[a]+shift[a]+.06
    if math.abs(d[a])<1e-8 then if o[a]<low or o[a]>high then return nil end
    else local u,v=(low-o[a])/d[a],(high-o[a])/d[a];if u>v then u,v=v,u end;lo=math.max(lo,u);hi=math.min(hi,v);if lo>hi then return nil end end
  end
  return lo
end
local function rayTri(o,d,a,b,c)
  local function cross(u,v) return {u[2]*v[3]-u[3]*v[2],u[3]*v[1]-u[1]*v[3],u[1]*v[2]-u[2]*v[1]} end
  local function sub(u,v) return {u[1]-v[1],u[2]-v[2],u[3]-v[3]} end
  local function dot(u,v) return u[1]*v[1]+u[2]*v[2]+u[3]*v[3] end
  local e,f=sub(b,a),sub(c,a);local h=cross(d,f);local det=dot(e,h);if math.abs(det)<1e-8 then return nil end
  local s=sub(o,a);local u=dot(s,h)/det;if u<0 or u>1 then return nil end
  local q=cross(s,e);local v=dot(d,q)/det;if v<0 or u+v>1 then return nil end
  local t=dot(f,q)/det;if t>.001 and t<.985 then return t end
end
local function selectObstruction(p)
  if p.roofOnlyReveal or not p.obstructionTarget or not p.cam then return nil end
  local o={p.cam.ex,p.cam.ey,p.cam.ez};local target=p.obstructionTarget;local d={target[1]-o[1],target[2]-o[2],target[3]-o[3]};local best,key=1,nil
  local function scan(batches,sx,sy)
    for _,batch in ipairs(batches or {}) do
      if batch.obstructions and not batch.liveKey and not batch.gateCell then
        for _,span in ipairs(batch.obstructions) do
          local hit=rayBox(o,d,span,sx,sy)
          if hit and hit<best then
            -- Cache only index maps for candidate batches. Positions stay in the existing mesh.
            if not batch.obstructionIndices then batch.obstructionIndices=batch.mesh:getVertexMap() end
            local idx=batch.obstructionIndices;local verts={}
            local function vertex(i)
              local a=verts[i];if not a then local x,y,z=batch.mesh:getVertex(i);a={x+sx,y+sy,z};verts[i]=a end;return a
            end
            for j=span.start,span.start+span.count-1,3 do
              local t=rayTri(o,d,vertex(idx[j]),vertex(idx[j+1]),vertex(idx[j+2]));if t and t<best then best,key=t,span.key end
            end
          end
        end
      end
    end
  end
  if p.staticTerrain then scan(p.staticTerrain.foliage,0,0);scan(p.staticTerrain.scenicFoliage,0,0) else scan(foliageMeshes,p.shiftX or 0,p.shiftY or 0) end
  for _,n in ipairs(p.connected or {}) do scan(n.entry.foliage,n.sx,n.sy) end
  return key
end
local function drawObstructionBatch(batch)
  local selected={};for _,s in ipairs(batch.obstructions or {}) do if s.key==activeObstruction then selected[#selected+1]=s end end
  if #selected==0 then love.graphics.draw(batch.mesh);return end
  local start=1;local mesh=batch.mesh;local total=#(batch.obstructionIndices or mesh:getVertexMap())
  for _,s in ipairs(selected) do
    if s.start>start then mesh:setDrawRange(start,s.start-start);love.graphics.draw(mesh) end
    send('uRoofFade',.78);mesh:setDrawRange(s.start,s.count);love.graphics.draw(mesh);send('uRoofFade',0)
    start=s.start+s.count
  end
  if start<=total then mesh:setDrawRange(start,total-start+1);love.graphics.draw(mesh) end
  mesh:setDrawRange()
end
local function drawFoliage(p, batches, excluded, only)
  batches = batches or foliageMeshes
  if #batches == 0 then return end
  love.graphics.setDepthMode("lequal", true)
  send("uTerrain", 0)
  send("uNewGroundOn", 0)
  send("uLit", 0)
  send("uEdge", 0)
  send("uCutout", 0.5)
  send("uShift", { p.shiftX or 0, p.shiftY or 0 })
  send("uLocalUV", 1)
  send("uRevealOn", 0)
  send("uRoofFade", 0)
  send("uOrigin", { 0, 0 })
  send("uSize", { 1, 1 })
  send("uBuildWin", 0)
  local c = p.cull
  if c then c = { c[1] - 80, c[2] - 80, c[3] + 80, c[4] + 80 } end
  for _, batch in ipairs(batches) do
    if not batch.atmosphere and (not batch.gateCell or not batch.gateLayout or (function() local x=(batch.gateCell-1)%batch.gateWidth;local y=math.floor((batch.gateCell-1)/batch.gateWidth);local mid=batch.gateLayout:midAt(x,y);if batch.gateIce then return mid==857 or mid==858 end;if batch.gateArrow then return mid==batch.gateArrow end;return mid==batch.gateMid or (batch.gateProvider and batch.gateProvider(x,y) and batch.gateProvider(x,y).kind=="solid") end)()) and (batch.landmark~="ship" or p.shipVisible==true) and (not batch.shipBerthRock or p.shipVisible~=true) and (not batch.liveKey or (p.cutVisible and p.cutVisible[batch.liveKey])) and (not excluded or not excluded[batch.owner]) and (not only or batch.owner == only)
      and (not c or (batch.landmark=="ship" and p.anne and p.anne.active) or (batch.x1 >= c[1] and batch.x0 <= c[3]
        and batch.y1 >= c[2] and batch.y0 <= c[4])) then
      local tex = batch.texture or foliageTextures[batch.kind] or foliageImage(batch.kind)
      if tex then
        send("uTex", tex)
        local bulb=batch.kind=="streetlightBulbL" or batch.kind=="streetlightBulbR"
        local movingShip=batch.landmark=="ship" and p.anne and p.anne.active
        if movingShip then send("uShift",{(p.shiftX or 0)+p.anne.dx,(p.shiftY or 0)+p.anne.dy}) end
        send("uBuildWin", batch.blueDoor and 2 or batch.windowGlass and 1 or batch.kind=="streetlight" and 3 or bulb and 4 or 0)
        local grass=batch.kind=="tallGrass"
        -- Only explicitly tagged ceilings can fade in indoor/cave maps.
        local roof=batch.caveRoof==true or batch.indoorRoof==true
        send("uRevealOn", (roof and p.roofOnlyReveal and not batch.caveWater) and 1 or 0)
        send("uRoofFade", roof and p.hideCaveRoof and .875 or 0)
        if grass then send("uGrassWind",1) end
        local fountain=batch.kind=="fountainWater" or batch.kind=="fountainJet"
        if fountain then send("uFountainFlow",1) end
        if batch.caveWater then send("uCaveWater",1);send("uRevealOn",0) end
        -- Ordered screen-door transparency only on roof fragments, never
        -- on the floor, cave walls, boulders, furniture or water.
        if not (batch.indoorRoof and p.hideCaveRoof) then
          if activeObstruction and not p.roofOnlyReveal and batch.obstructions then drawObstructionBatch(batch) else love.graphics.draw(batch.mesh) end
        end
        if movingShip then send("uShift",{p.shiftX or 0,p.shiftY or 0}) end
        send("uRoofFade",0)
        if batch.caveWater then send("uCaveWater",0) end
        if fountain then send("uFountainFlow",0) end
        if grass then send("uGrassWind",0) end
      end
    end
  end
  send("uGrassWind", 0)
  send("uBuildWin", 0)
  send("uLocalUV", 0)
  send("uRevealOn", 0)
  send("uRoofFade", 0)
  -- Every terrain/ground/reflection pass shares one shader. Restore the
  -- map sampling uniforms after GLB textures, otherwise a following native
  -- ground or backdrop pass samples the LAST FOLIAGE PNG at the wrong UV.
  send("uTex", p.ground)
  send("uOrigin", { p.groundX, p.groundY })
  send("uSize", { p.ground:getWidth(), p.ground:getHeight() })
  send("uNewGroundOn", p.newGround and 1 or 0)
  send("uCutout", -1)
  send("uEdge", 1)
  send("uTerrain", 1)
  send("uLit", (p.light ~= false and lightImage ~= nil) and 1 or 0)
end

function Scene.piecesDrawn() return Scene._drawnPieces or 0, terrainPieces and #terrainPieces or 0 end

-- The baked sun/ambient texture for the terrain (nil = no lighting).
-- keep: the image belongs to the caller (a whole map's, kept for coming
-- back), so it is not released when replaced.
local keptLight = setmetatable({}, { __mode = "k" })
function Scene.setLight(image, x, y, w, h, keep)
  if lightImage and lightImage ~= image and not keptLight[lightImage] then lightImage:release() end
  if image and keep then keptLight[image] = true end
  lightImage = image
  lightRect = image and { x, y, w, h } or nil
end

-- Test52A-R: capture/restore the *existing GPU meshes*, without rebuilding
-- any geometry or uploading another mesh when a player revisits a map.
-- Called once after a completed camera-view build, never while a build is pending.
function Scene.keepCurrentView()
  if terrainPieces or not meshes.terrain or not meshes.terrain.mesh or meshes.terrain.count <= 0 then
    return nil
  end
  local terrain = meshes.terrain
  keptTerrain[terrain.mesh] = true
  for _, batch in ipairs(foliageMeshes) do
    if batch.mesh then keptFoliage[batch.mesh] = true end
  end
  if lightImage then keptLight[lightImage] = true end
  return { terrain = terrain, foliage = foliageMeshes, light = lightImage, lightRect = lightRect }
end

function Scene.useKeptView(view)
  if not (view and view.terrain and view.terrain.mesh and view.terrain.count > 0) then return false end
  local old = meshes.terrain
  if old and old ~= view.terrain and old.mesh and not keptTerrain[old.mesh] then old.mesh:release() end
  releaseFoliage() -- cached foliage meshes survive their previous scene
  meshes.terrain = view.terrain
  foliageMeshes = view.foliage or {}
  terrainPieces = nil
  local r = view.lightRect
  Scene.setLight(view.light, r and r.x or 0, r and r.y or 0,
    r and r.w or 0, r and r.h or 0, true)
  return true
end

-- A finished view may be superseded by a larger one on the same map.
-- Do not free a mesh that is still being drawn.
function Scene.forgetKeptView(view)
  if not view then return end
  local m = view.terrain
  if m and m.mesh then
    keptTerrain[m.mesh] = nil
    if meshes.terrain ~= m then pcall(m.mesh.release, m.mesh) end
  end
  for _, batch in ipairs(view.foliage or {}) do
    if batch.mesh then
      keptFoliage[batch.mesh] = nil
      local active = false
      for _, nowBatch in ipairs(foliageMeshes) do
        if nowBatch == batch then active = true break end
      end
      if not active then pcall(batch.mesh.release, batch.mesh) end
    end
  end
  if view.light then
    keptLight[view.light] = nil
    if lightImage ~= view.light then pcall(view.light.release, view.light) end
  end
end

local function white()
  if not whiteImage then
    local d = love.image.newImageData(1, 1)
    d:setPixel(0, 0, 1, 1, 1, 1)
    whiteImage = love.graphics.newImage(d)
  end
  return whiteImage
end

-- a soft round glow, bright core fading out (fireflies)
local glowImage
local function glowTexture()
  if glowImage then return glowImage end
  local n = 16
  local data = love.image.newImageData(n, n)
  for y = 0, n - 1 do
    for x = 0, n - 1 do
      local dx, dy = (x + 0.5 - n / 2) / (n / 2), (y + 0.5 - n / 2) / (n / 2)
      local d = math.sqrt(dx * dx + dy * dy)
      local a = d < 1 and ((1 - d) ^ 2.2 + (d < 0.22 and 0.6 or 0)) or 0
      data:setPixel(x, y, 1, 1, 1, math.min(1, a))
    end
  end
  glowImage = love.graphics.newImage(data)
  glowImage:setFilter("linear", "linear")
  return glowImage
end

-- a soft round puff, evenly dense with a fuzzy edge (chimney smoke)
local puffImage
local function puffTexture()
  if puffImage then return puffImage end
  local n = 16
  local data = love.image.newImageData(n, n)
  for y = 0, n - 1 do
    for x = 0, n - 1 do
      local dx, dy = (x + 0.5 - n / 2) / (n / 2), (y + 0.5 - n / 2) / (n / 2)
      local d2 = dx * dx + dy * dy
      local a = d2 < 1 and (1 - d2) ^ 1.3 or 0
      data:setPixel(x, y, 1, 1, 1, a)
    end
  end
  puffImage = love.graphics.newImage(data)
  puffImage:setFilter("linear", "linear")
  return puffImage
end

-- a small solid oval with a soft rim (footprints)
local printImage
local function printTexture()
  if printImage then return printImage end
  local n = 8
  local data = love.image.newImageData(n, n)
  for y = 0, n - 1 do
    for x = 0, n - 1 do
      local dx, dy = (x + 0.5 - n / 2) / (n / 2), (y + 0.5 - n / 2) / (n / 2)
      local d = math.sqrt(dx * dx + dy * dy)
      data:setPixel(x, y, 1, 1, 1, d < 0.7 and 1 or (d < 1 and (1 - d) / 0.3 or 0))
    end
  end
  printImage = love.graphics.newImage(data)
  printImage:setFilter("linear", "linear")
  return printImage
end

local function shadowTexture()
  if shadowImage then return shadowImage end
  local w, h = 16, 8
  local data = love.image.newImageData(w, h)
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      local dx = (x + 0.5 - w / 2) / (w / 2)
      local dy = (y + 0.5 - h / 2) / (h / 2)
      local d = math.sqrt(dx * dx + dy * dy)
      local a = d < 1 and (1 - d * d) * 0.38 or 0
      data:setPixel(x, y, 0, 0, 0, a)
    end
  end
  shadowImage = love.graphics.newImage(data)
  shadowImage:setFilter("linear", "linear")
  return shadowImage
end

-- actors = { { x, y, z (feet), sx, sy (slot origin in the atlas) }, ... }
-- slot geometry: SLOT_W x SLOT_H, feet at (FOOT_X, FOOT_Y)
-- Solid characters (after Voxel Characters by last_swagger, whose SLAB
-- shape gives each sprite a body a few pixels deep).  Here the body is made
-- on the GPU: `depth` darkened copies of the sprite stand 1px apart behind
-- it, so the cut-out silhouette gains thickness -- a dark top edge from this
-- tilted camera, and dark sides toward the screen edges -- with no per-frame
-- read-back of the sprite.  depth 0 = flat cards.
local SIDE_SHADE = 0.32

-- Breathing (after last_swagger's Voxel Characters): each character's
-- body rises and settles a fraction of a pixel, scaled from the feet, on
-- its own slow clock so a crowd never breathes in step.  Its clock is
-- tied to the cell it stands on.
-- amp: height change as a fraction (0 = off); now: seconds
function Scene.breathScale(x, y, amp, now)
  if not amp or amp <= 0 then return 1 end
  local cx, cy = math.floor(x / 16), math.floor(y / 16)
  local h = (cx * 73856093 + cy * 19349663) % 1000 / 1000
  local period = 2.8 + h * 1.4
  local phase = h * 6.2832
  return 1 + amp * (0.5 + 0.5 * math.sin((now or 0) * 6.2832 / period + phase))
end

-- Blinking: a blink every 3.5 to 6 s, an eighth of a second long, each
-- character on its own clock (by the cell it stands on, like its breath).
function Scene.blinking(x, y, now)
  local cx, cy = math.floor(x / 16), math.floor(y / 16)
  local h = (cx * 83492791 + cy * 2971215073) % 1000 / 1000
  local period = 3.5 + h * 2.5
  return ((now or 0) + h * period) % period < 0.12
end

function Scene.setActors(actors, SLOT_W, SLOT_H, FOOT_X, FOOT_Y, depth, breath, now, blink)
  Scene.npcActorRows=actors
  depth = depth or 0
  local verts, idx, nv, ni = {}, {}, 0, 0
  local sverts, sidx, snv, sni = {}, {}, 0, 0
  for _, a in ipairs(actors) do
    local x, y, z = a.x, a.y, a.z
    local u0, v0 = a.sx, a.sy
    local l, r = -FOOT_X, SLOT_W - FOOT_X
    local t, b = FOOT_Y, FOOT_Y - SLOT_H -- up is +
    local bs = Scene.breathScale(x, y, breath, now)
    local blinkNow = blink and Scene.blinking(x, y, now)
    if blinkNow then Scene.blinkFrames = (Scene.blinkFrames or 0) + 1 end
    t, b = t * bs, b * bs
    -- a character standing in a shadow is shaded like the ground under it
    local cr, cg, cb = a.lr or 1, a.lg or 1, a.lb or 1
    -- layers a third of a pixel apart, so the body stays one solid edge even
    -- under INDOOR ZOOM (1px apart, zoomed 3x, they showed as stripes)
    local steps = math.floor(depth * 3 + 0.5)
    for layer = steps, 0, -1 do
      -- each layer a little further north (behind), and darker: the sides
      local ly = y - layer / 3
      local k = layer == 0 and 1 or SIDE_SHADE
      local r1, g1, b1 = cr * k, cg * k, cb * k
      -- the front layer of a blinking character carries the blink flag
      local fa = (blinkNow and layer == 0) and 0.988 or 1
      nv = nv + 4
      verts[nv - 3] = { x, ly, z, u0, v0, l, t, r1, g1, b1, fa }
      verts[nv - 2] = { x, ly, z, u0 + SLOT_W, v0, r, t, r1, g1, b1, fa }
      verts[nv - 1] = { x, ly, z, u0 + SLOT_W, v0 + SLOT_H, r, b, r1, g1, b1, fa }
      verts[nv] = { x, ly, z, u0, v0 + SLOT_H, l, b, r1, g1, b1, fa }
      idx[ni + 1], idx[ni + 2], idx[ni + 3] = nv - 3, nv - 2, nv - 1
      idx[ni + 4], idx[ni + 5], idx[ni + 6] = nv - 3, nv - 1, nv
      ni = ni + 6
    end
    if a.shadow ~= false then
      local gz = (a.ground or z) + 0.4
      -- centred right under the feet: further south it showed as a dark
      -- blob floating below the sprite ("shadows are floating")
      local sy = y - 2 -- mostly under and behind the feet, peeking out around them
      snv = snv + 4
      sverts[snv - 3] = { x - 6, sy - 2.5, gz, 0, 0, 0, 0, 1, 1, 1, 1 }
      sverts[snv - 2] = { x + 6, sy - 2.5, gz, 16, 0, 0, 0, 1, 1, 1, 1 }
      sverts[snv - 1] = { x + 6, sy + 2.5, gz, 16, 8, 0, 0, 1, 1, 1, 1 }
      sverts[snv] = { x - 6, sy + 2.5, gz, 0, 8, 0, 0, 1, 1, 1, 1 }
      sidx[sni + 1], sidx[sni + 2], sidx[sni + 3] = snv - 3, snv - 2, snv - 1
      sidx[sni + 4], sidx[sni + 5], sidx[sni + 6] = snv - 3, snv - 1, snv
      sni = sni + 6
    end
  end
  fill("actors", verts, nv, idx, ni)
  fill("shadows", sverts, snv, sidx, sni)
end

-- A flat quad on the ground carrying a screen-space layer (the engine's OAM
-- field sprites) under the 3D camera, the way Tilt anchors its overlays.
-- The flat map as one ground quad just under the voxels.  Where the voxel
-- mesh does not reach yet (a new area still building in the background) the
-- player sees the map flat instead of a hole in the world.  Sits below water
-- (-2) so it never shows through anything that was built.
function Scene.setWeather(verts, nv, idx, ni)
  fill("weather", verts, nv, idx, ni)
end

function Scene.setPrints(v, n, idx, ni, wv, wn, widx, wni)
  fill("prints", v, n or 0, idx, ni)
  fill("wakes", wv or {}, wn or 0, widx or {}, wni or 0)
end

function Scene.setSmoke(cv, cn, ci, cni, pv, pn, pi, pni)
  fill("chimneys", cv, cn or 0, ci, cni)
  fill("puffs", pv, pn or 0, pi, pni)
end

function Scene.count(name)
  local m = meshes[name]
  return m and m.count or 0
end

-- cave dust and drips (caves.lua): soft glows drawn over the scene
function Scene.setCaveFx(v, n, idx, ni)
  fill("cavefx", v, n or 0, idx, ni)
end

-- waterfall mist, spray and froth (falls.lua): soft glows over the scene
function Scene.setFallsFx(v, n, idx, ni)
  fill("fallsfx", v, n or 0, idx, ni)
end

function Scene.setCritters(gv, gn, gi, gni, bv, bn, bi, bni)
  fill("flies", gv, gn or 0, gi, gni)
  fill("birds", bv, bn or 0, bi, bni)
end

function Scene.setBackdrop(x, y, w, h)
  local z = -3
  local verts = {
    { x, y, z, x, y, 0, 0, 0.92, 0.92, 0.92, 1 },
    { x + w, y, z, x + w, y, 0, 0, 0.92, 0.92, 0.92, 1 },
    { x + w, y + h, z, x + w, y + h, 0, 0, 0.92, 0.92, 0.92, 1 },
    { x, y + h, z, x, y + h, 0, 0, 0.92, 0.92, 0.92, 1 },
  }
  fill("backdrop", verts, 4, { 1, 2, 3, 1, 3, 4 }, 6)
end

-- Scenic Kanto filler: meshes ONLY the visual background of unmapped world
-- outside the 37 ROM layouts.  It does not add movement, collision or warps.
-- An 816x800 shared image (2px per metatile) replaces huge atlas textures.
local worldFillerKey
function Scene.setWorldFiller(pos, heights, protectedMaps, heightAt)
  if not pos or not heights then
    if worldFillerKey then
      worldFillerKey = nil
      fill("worldFiller", {}, 0)
    end
    return
  end
  if pos.name == worldFillerKey then return end
  worldFillerKey = pos.name
  local STEP = 8 -- eight FireRed metatiles, coarse distant low-poly relief
  local x0 = math.max(0, math.floor((pos.x - 68) / STEP) * STEP)
  local y0 = math.max(0, math.floor((pos.y - 68) / STEP) * STEP)
  local x1 = math.min(408, math.ceil((pos.x + pos.w + 68) / STEP) * STEP)
  local y1 = math.min(400, math.ceil((pos.y + pos.h + 68) / STEP) * STEP)
  local verts, indices, nv, ni = {}, {}, 0, 0
  local function insideMapped(tx, ty)
    if not protectedMaps then return false end
    for _, a in pairs(protectedMaps) do
      if tx >= a.x and ty >= a.y and tx < a.x + a.w and ty < a.y + a.h then
        return true
      end
    end
    return false
  end
  local function touchesMapped(x, y, ex, ey)
    if not protectedMaps then return false end
    for _, a in pairs(protectedMaps) do
      if x < a.x + a.w and ex > a.x and y < a.y + a.h and ey > a.y then
        return true
      end
    end
    return false
  end
  local function vertex(tx, ty)
    local px, py = (tx - pos.x) * 16, (ty - pos.y) * 16
    local hx, hy = math.min(407, math.max(0, tx)), math.min(399, math.max(0, ty))
    -- The gap filler is scenic background, not a second elevation system.
    -- Tall generated plates could float over (or hide) the real ROM terrain
    -- as the camera orbited. Keep its texture, but set one low, flat Z.
    -- TEST50: just under the real ground nearest to this tile (never above
    -- it), instead of one flat z = -6 that left a 100+ px void under raised
    -- routes.  Still scenery: depth-tested, writes no depth.
    local z = -6
    if heightAt then
      local hh = heightAt(hx, hy)
      if type(hh) == "number" then z = math.max(-6, hh - 6) end
    end
    nv = nv + 1
    verts[nv] = { px, py, z, tx * 2, ty * 2, 0, 0, 1, 1, 1, 1 }
  end
  local function quad(x, y, ex, ey)
    local first = nv + 1
    vertex(x, y); vertex(ex, y); vertex(ex, ey); vertex(x, ey)
    indices[ni+1], indices[ni+2], indices[ni+3] = first, first+1, first+2
    indices[ni+4], indices[ni+5], indices[ni+6] = first, first+2, first+3
    ni = ni + 6
  end
  for y = y0, y1 - 1, STEP do
    for x = x0, x1 - 1, STEP do
      local ex, ey = math.min(x1, x + STEP), math.min(y1, y + STEP)
      if not touchesMapped(x, y, ex, ey) then
        quad(x, y, ex, ey)
      else
        -- Subdivide only at real region boundaries.  This avoids large
        -- scenic triangles crossing the live map when the camera rotates.
        for cy = y, ey - 1 do
          for cx = x, ex - 1 do
            if not insideMapped(cx, cy) then quad(cx, cy, cx + 1, cy + 1) end
          end
        end
      end
    end
  end
  fill("worldFiller", verts, nv, indices, ni)
end

function Scene.setOverlay(x, y, w, h, z)
  local verts = {
    { x, y, z, 0, 0, 0, 0, 1, 1, 1, 1 },
    { x + w, y, z, w, 0, 0, 0, 1, 1, 1, 1 },
    { x + w, y + h, z, w, h, 0, 0, 1, 1, 1, 1 },
    { x, y + h, z, 0, h, 0, 0, 1, 1, 1, 1 },
  }
  fill("overlay", verts, 4, { 1, 2, 3, 1, 3, 4 }, 6)
end

local function drawMesh(name)
  local m = meshes[name]
  if m and m.count > 0 then love.graphics.draw(m.mesh) end
end

-- the terrain: the single mesh, or the pieces of a whole map in view
local function drawTerrain()
  if not terrainPieces then return drawMesh("terrain") end
  local c, n = cullRect, 0
  for _, pc in ipairs(terrainPieces) do
    if pc.mesh and pc.count > 0 and (not c or (pc.x1 >= c[1] and pc.x0 <= c[3] and pc.y1 >= c[2] and pc.y0 <= c[4])) then
      love.graphics.draw(pc.mesh)
      n = n + 1
    end
  end
  Scene._drawnPieces = n
end

-- Cached neighbour bodies share the active camera/depth buffer, but retain
-- their own mesh-space offset and baked light. Primary margin is masked
-- only where a completed body is actually available.
local liveRockMeshes={}
function Scene.rockReady(kind)
  local t=kind=='strength' and 'landrock1' or 'landrock2'
  if not foliageImage(t) then return false end
  if not liveRockMeshes[kind] then
    local ok,b=pcall(Scene.buildFoliage,{{type=t,owner='liveRock',x=0,y=0,z=0,scale=kind=='strength' and 0.85 or 0.62}})
    if ok and b and b[1] and b[1].mesh then liveRockMeshes[kind]=b end
  end
  return liveRockMeshes[kind]~=nil
end
function Scene.drawLiveRocks(p)
  for _,o in ipairs(p.rockActors or {}) do
    local b=liveRockMeshes[o.kind]
    if b then
      send("uRockLift",o.z)
      drawFoliage({shiftX=o.x,shiftY=o.y,ground=p.ground,groundX=p.groundX,groundY=p.groundY,tint=p.tint,desat=p.desat},b)
      send("uRockLift",0)
    end
  end
end
-- Shared approved cinematic geometry, converted once per needed heading.
local ferryMeshes={}
function Scene.ferryReady(angle)
  angle=angle or 0
  if ferryMeshes[angle]~=nil then return ferryMeshes[angle]~=false end
  local ok,b=pcall(function()
    local raw=assert(foliageRead('assets/ships/seagallop.bin'))
    local n,k=love.data.unpack('<I4',raw)
    assert(n>0 and n%3==0 and #raw==4+n*16)
    local rows={{},{}}
    for i=1,n,3 do
      local tri,glass={},true
      for j=1,3 do
        local x,y,z,r,g,b,a
        x,y,z,r,g,b,a,k=love.data.unpack('<fffBBBB',raw,k)
        glass=glass and a>127
        local xx,yy=x*8,z*8
        if angle==1 then xx,yy=-yy,xx end
        tri[j]={xx,yy,y*8,.5,.5,0,0,r/255,g/255,b/255,1}
      end
      local dest=rows[glass and 2 or 1];for _,v in ipairs(tri) do dest[#dest+1]=v end
    end
    local batches={}
    for j,v in ipairs(rows) do if #v>0 then
      batches[#batches+1]={kind='ferry',texture=white(),windowGlass=j==2,mesh=love.graphics.newMesh(Scene.FORMAT,v,'triangles','static'),x0=-24,x1=24,y0=-24,y1=24}
    end end
    return batches
  end)
  ferryMeshes[angle]=ok and b or false
  return ok
end
function Scene.drawLiveFerry(p)
  for _,o in ipairs(p.ferryActors or {}) do
    local b=ferryMeshes[o.angle or 0]
    if b then
      send('uRockLift',o.z or -11)
      drawFoliage({shiftX=o.x,shiftY=o.y,ground=p.ground,groundX=p.groundX,groundY=p.groundY,tint=p.tint,desat=p.desat,light=false},b)
      send('uRockLift',0)
    end
  end
end
local function drawConnected(p)
  if p.staticTerrain then
    -- Dedicated static terrain draw: every map owns its texture and mesh.
    -- No capture sampling, overlap masking, or camera-view replacement.
    local function body(e,sx,sy)
      send("uShift",{sx,sy})
      send("uSeaWorldOrigin",e.seaOrigin or {sx,sy})
      send("uSeaMaskMode",e.seaMaterial and 1 or 2)
      if e.seaMaterial then send("uSeaMask",e.seaMaterial) end
      send("uTex",e.texture)
      send("uOrigin",{sx,sy})
      send("uSize",{e.texture:getWidth(),e.texture:getHeight()})
      send("uEdge",0)
      send("uMapMaskCount",0)
      send("uMapClipOn",0)
      for _,pc in ipairs(e.pieces) do
        if pc.mesh and pc.count>0 then love.graphics.draw(pc.mesh) end
      end
    end
    send("uNewGroundOn",0)
    local e=p.staticTerrain
    if e.scenery and e.scenery.mesh then
      send("uShift",{0,0});send("uSeaWorldOrigin",e.seaOrigin or {0,0})
      send("uSeaMaskMode",2);send("uTex",white());send("uOrigin",{0,0});send("uSize",{1,1})
      send("uEdge",0);send("uMapMaskCount",0);send("uMapClipOn",0);send("uLit",0)
      love.graphics.draw(e.scenery.mesh)
    end
    if e.scenerySea and e.scenerySea.mesh then
      send("uShift",{0,0});send("uSeaWorldOrigin",e.seaOrigin or {0,0})
      send("uSeaMaskMode",3);send("uTex",white());send("uOrigin",{0,0});send("uSize",{1,1})
      send("uEdge",0);send("uMapMaskCount",0);send("uMapClipOn",0);send("uLit",0)
      love.graphics.draw(e.scenerySea.mesh)
    end
    if e.offshore and e.offshore.mesh then
      send("uShift",{0,0});send("uSeaWorldOrigin",e.seaOrigin or {0,0})
      send("uSeaMaskMode",3);send("uTex",e.texture);send("uOrigin",{0,0});send("uSize",{1,1});send("uEdge",0)
      send("uMapMaskCount",0);send("uMapClipOn",0);send("uLit",0)
      love.graphics.draw(e.offshore.mesh)
    end
    for _,q in ipairs(e.scenicProxies or {}) do
      local r=q.rect
      local present=false
      local masks={}
      local function cover(a)
        if not a then return end
        if a[1]<=r[1] and a[2]<=r[2] and a[3]>=r[3] and a[4]>=r[4] then
          present=true
        elseif a[1]<r[3] and a[3]>r[1] and a[2]<r[4] and a[4]>r[2] and #masks<8 then
          masks[#masks+1]=a
        end
      end
      cover({0,0,e.grid.cols*16,e.grid.rows*16})
      for _,n in ipairs(p.connected or {}) do
        if n.entry.mapName==q.name then present=true;break end
        -- Partial overlap clips only the covered portion, not the whole proxy.
        cover(n.rect)
      end
      -- The 560px detail cull rectangle is much shorter than the 3000px
      -- third-person frustum. Keep cheap distant bodies resident and let
      -- GPU clipping handle direction changes, even with distance fog off.
      if not present then
        send("uShift",{0,0});send("uSeaWorldOrigin",e.seaOrigin or {0,0})
        send("uTex",white());send("uOrigin",{0,0});send("uSize",{1,1});send("uEdge",0)
        local count=#masks
        if count>0 then
          for j=count+1,8 do masks[j]={0,0,0,0} end
          send("uMapMasks",unpack(masks))
        end
        send("uMapMaskCount",count);send("uMapClipOn",0);send("uLit",0)
        if q.land.mesh then send("uSeaMaskMode",2);love.graphics.draw(q.land.mesh) end
        if q.sea.mesh then send("uSeaMaskMode",3);love.graphics.draw(q.sea.mesh) end
        send("uMapMaskCount",0)
      end
    end
    if p.overlook then
      local q=p.overlook
      send('uRockLift',q.z)
      body(q.entry,q.sx,q.sy)
      send('uRockLift',0)
    end
    body(p.staticTerrain,0,0)
    for _,n in ipairs(p.connected or {}) do body(n.entry,n.sx,n.sy) end
    send("uSeaMaskMode",0)
    local function trees(e,sx,sy)
      local c=p.cull
      local hideRoof=false
      if e.cave and p.cam then
        local x,y=math.floor((p.cam.ex-sx)/16),math.floor((p.cam.ey-sy)/16)
        local roof=x>=0 and y>=0 and x<e.grid.cols and y<e.grid.rows and e.grid.caveCeil[y*e.grid.cols+x+1]
        hideRoof=not roof or p.cam.ez>=roof-1
      elseif e.customRoom and p.cam and e.grid.roofedRoom then
        local x,y=math.floor((p.cam.ex-sx)/16),math.floor((p.cam.ey-sy)/16)
        local roof=x>=0 and y>=0 and x<e.grid.cols and y<e.grid.rows and e.grid.caveCeil[y*e.grid.cols+x+1]
        hideRoof=roof and p.cam.ez>=roof-1 or (not roof and p.cam.ez>=37)
      elseif e.customForest and p.cam then
        hideRoof=p.cam.ez>=64
      elseif e.gym and p.cam then
        hideRoof=p.cam.ez>=43
      end
      drawFoliage({hideCaveRoof=hideRoof,roofOnlyReveal=p.roofOnlyReveal,shiftX=sx,shiftY=sy,cull=c and {c[1]-sx,c[2]-sy,c[3]-sx,c[4]-sy},
        ground=e.texture,groundX=sx,groundY=sy,light=false,tint=p.tint,desat=p.desat,lampNight=p.lampNight,shipVisible=p.shipVisible,anne=(e==p.staticTerrain and p.anne or nil),cutVisible=(e==p.staticTerrain and p.cutVisible or nil)},e.foliage)
    end
    if e.scenicFoliage then
      drawFoliage({shiftX=0,shiftY=0,cull=p.cull,ground=e.texture,groundX=0,groundY=0,light=false,tint=p.tint,desat=p.desat},e.scenicFoliage)
    end
    if p.overlook then
      local q=p.overlook
      send('uRockLift',q.z)
      drawFoliage({shiftX=q.sx,shiftY=q.sy,ground=q.entry.texture,groundX=q.sx,groundY=q.sy,roofOnlyReveal=true,light=false,tint=p.tint,desat=p.desat},q.entry.foliage)
      send('uRockLift',0)
    end
    trees(p.staticTerrain,0,0)
    for _,n in ipairs(p.connected or {}) do trees(n.entry,n.sx,n.sy) end
    Scene.drawLiveRocks(p)
    Scene.drawLiveFerry(p)
    send("uShift",{0,0})
    send("uTex",p.ground)
    send("uOrigin",{p.groundX,p.groundY})
    send("uSize",{p.ground:getWidth(),p.ground:getHeight()})
    return
  end
  local nb = p.connected or {}
  local masks, owners = {}, {}
  for i = 1, 8 do
    masks[i] = nb[i] and nb[i].rect or {0,0,0,0}
    if nb[i] then
      -- A terrain body may have no usable owner foliage yet. Do not mask the
      -- carried primary's trees until the replacement owner batch exists.
      for _, batch in ipairs(nb[i].entry.foliage or {}) do
        if tostring(batch.owner) == nb[i].id then owners[nb[i].id] = true; break end
      end
    end
  end
  send("uMapMasks", unpack(masks))
  send("uMapMaskCount", #nb)
  send("uMapClipOn", 0)
  drawTerrain()
  send("uMapMaskCount", 0)
  drawFoliage(p, nil, owners)
  local primaryCull = cullRect
  for _, n in ipairs(nb) do
    local e, sx, sy = n.entry, n.sx, n.sy
    local c = p.cull
    if c then
      local dx, dy = (p.shiftX or 0) - sx, (p.shiftY or 0) - sy
      c = {c[1]+dx,c[2]+dy,c[3]+dx,c[4]+dy}
    end
    send("uShift", {sx,sy})
    local lit = p.light ~= false and e.light ~= nil
    send("uLight", lit and e.light or white())
    send("uLightRect", {e.grid.px,e.grid.py,e.grid.vcols*4,e.grid.vrows*4})
    send("uLit", lit and 1 or 0)
    send("uWinOn", 0)
    send("uMapClip", n.rect)
    send("uMapClipOn", 1)
    for _, pc in ipairs(e.pieces or {}) do
      if pc.mesh and pc.count > 0 and (not c or (pc.x1 >= c[1] and pc.x0 <= c[3] and pc.y1 >= c[2] and pc.y0 <= c[4])) then
        love.graphics.draw(pc.mesh)
      end
    end
    send("uMapClipOn", 0)
    drawFoliage({shiftX=sx,shiftY=sy,cull=c,ground=p.ground,groundX=p.groundX,groundY=p.groundY,newGround=p.newGround,light=p.light}, e.foliage, nil, n.id)
  end
  cullRect = primaryCull
  send("uShift", {p.shiftX or 0,p.shiftY or 0})
  local lit = p.light ~= false and lightImage ~= nil
  send("uLight", lit and lightImage or white())
  send("uLightRect", lit and lightRect or {0,0,1,1})
  send("uLit", lit and 1 or 0)
  send("uWinOn", lit and lightImage:getHeight() >= math.floor(lightRect[4]/4)*2-1 and 1 or 0)
end

local function terrainReady()
  if terrainPieces then return #terrainPieces > 0 end
  return meshes.terrain ~= nil and meshes.terrain.count > 0
end

local skyMesh
local function skyGradient(w, h, top, bottom)
  -- one reusable mesh: creating a Mesh every frame is a GPU allocation
  if not skyMesh then
    skyMesh = love.graphics.newMesh(4, "fan", "dynamic")
  end
  skyMesh:setVertices({
    { 0, 0, 0, 0, top[1], top[2], top[3], 1 },
    { w, 0, 0, 0, top[1], top[2], top[3], 1 },
    { w, h, 0, 0, bottom[1], bottom[2], bottom[3], 1 },
    { 0, h, 0, 0, bottom[1], bottom[2], bottom[3], 1 },
  })
  love.graphics.draw(skyMesh)
end

-- Shared N64-style painted panoramic sky. Fail gracefully on older GPUs.
local retroSkyShader,retroSkyImage,retroSkyFailed
local function retroSky(p,w,h)
  if retroSkyFailed or not p.openSky or not p.cam or not foliageRead then return false end
  if not retroSkyShader then
    local ok,err=pcall(function()
      retroSkyImage=love.graphics.newImage(love.filesystem.newFileData(assert(foliageRead('ground/retro_sky_clouds.png')),'retro_sky_clouds.png'))
      retroSkyImage:setFilter('linear','linear');retroSkyImage:setWrap('repeat','clamp')
      retroSkyShader=love.graphics.newShader([[
        extern Image cloudMap; extern vec3 skyHi; extern vec3 skyLo;
        extern vec3 eyeRight; extern vec3 eyeUp; extern vec3 eyeBack;
        extern vec2 screenSize; extern vec2 lens; extern float cloudStrength;
        vec4 effect(vec4 color, Image tex, vec2 uv, vec2 px) {
          vec2 q=px/screenSize*2.0-1.0;
          vec3 ray=normalize(eyeRight*q.x*lens.x-eyeUp*q.y*lens.y-eyeBack);
          float elevation=clamp(ray.z,0.0,1.0);
          vec3 c=mix(skyLo,skyHi,smoothstep(0.0,0.85,elevation));
          vec2 at=vec2(atan(ray.y,ray.x)/6.2831853+0.5,1.0-elevation);
          vec4 cloud=Texel(cloudMap,at);
          c=mix(c,cloud.rgb,cloud.a*cloudStrength*smoothstep(0.0,0.12,elevation));
          return vec4(c,1.0);
        }
      ]])
    end)
    if not ok then retroSkyFailed=true;return false end
  end
  local cam=p.cam;local sky=p.sky or {};local strength=sky.clouds or 0
  local ok=pcall(function()
    local sh=retroSkyShader;sh:send('cloudMap',retroSkyImage);sh:send('skyHi',p.skyTop);sh:send('skyLo',p.skyBottom)
    sh:send('eyeRight',cam.xa);sh:send('eyeUp',cam.ya);sh:send('eyeBack',cam.za);sh:send('screenSize',{w,h});sh:send('lens',{cam.aspect/cam.f,1/cam.f});sh:send('cloudStrength',strength)
    love.graphics.setShader(sh);love.graphics.rectangle('fill',0,0,w,h);love.graphics.setShader()
  end)
  if not ok then love.graphics.setShader();retroSkyFailed=true end
  return ok
end

-- the reflection canvas and its own depth buffer (half the target's size)
local reflDepth
reflTargets = function(w, h)
  if reflCanvas and reflCanvas:getWidth() == w and reflCanvas:getHeight() == h and reflDepth then
    return reflCanvas, reflDepth
  end
  if reflCanvas then reflCanvas:release() end
  if reflDepth then reflDepth:release() end
  reflCanvas, reflDepth = nil, nil
  local ok, c = pcall(love.graphics.newCanvas, w, h, { dpiscale = 1 })
  if not ok then return nil end
  c:setFilter("linear", "linear")
  local fmt = depthFormat or "depth16"
  local okD, d = pcall(love.graphics.newCanvas, w, h, { format = fmt, readable = false, dpiscale = 1 })
  if not okD then
    okD, d = pcall(love.graphics.newCanvas, w, h, { format = fmt, dpiscale = 1 })
  end
  if not okD then c:release() return nil end
  reflCanvas, reflDepth = c, d
  return c, d
end

-- Cloud shadows: soft blobs in a tiling 128x128 pattern (value noise, a
-- few octaves, wrapped so it tiles), thresholded into separate clouds.
local cloudImage
local function cloudTexture()
  if cloudImage then return cloudImage end
  local N = 128
  local function hash(x, y, p)
    local h = (x * 374761393 + y * 668265263 + p * 1442695041) % 2147483647
    h = (h * 1274126177) % 2147483647
    return (h % 10000) / 10000
  end
  local function noise(x, y, period, p)
    local x0, y0 = math.floor(x), math.floor(y)
    local fx, fy = x - x0, y - y0
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    local function g(i, j) return hash((x0 + i) % period, (y0 + j) % period, p) end
    local a = g(0, 0) + (g(1, 0) - g(0, 0)) * fx
    local b = g(0, 1) + (g(1, 1) - g(0, 1)) * fx
    return a + (b - a) * fy
  end
  local data = love.image.newImageData(N, N)
  for y = 0, N - 1 do
    for x = 0, N - 1 do
      local v, amp, tot = 0, 1, 0
      for o = 0, 3 do
        local period = 4 * 2 ^ o
        v = v + amp * noise(x / N * period, y / N * period, period, o + 1)
        tot = tot + amp
        amp = amp * 0.5
      end
      v = v / tot
      local c = math.min(1, math.max(0, (v - 0.5) / 0.16))
      c = c * c * (3 - 2 * c)
      data:setPixel(x, y, c, c, c, 1)
    end
  end
  cloudImage = love.graphics.newImage(data)
  cloudImage:setFilter("linear", "linear")
  cloudImage:setWrap("repeat", "repeat")
  return cloudImage
end
Scene._cloudTexture = cloudTexture

-- The sky behind the map: clouds drifting across it by day, stars at
-- night.  Screen space, under everything (what stands in front hides it).
local skyStars
local function skyDecor(w, h, sky)
  if not sky then return end
  local band = h * 0.42 -- (the sky shows above the far edge of the map)
  if (sky.stars or 0) > 0.01 then
    if not skyStars then
      skyStars = {}
      local r = love.math.newRandomGenerator(7)
      for i = 1, 90 do skyStars[i] = { r:random(), r:random() ^ 1.6, r:random() * 6.28, 0.6 + r:random() * 1.4 } end
    end
    local t = sky.time or 0
    for _, st in ipairs(skyStars) do
      local a = sky.stars * (0.45 + 0.55 * (0.5 + 0.5 * math.sin(t * 1.3 + st[3])))
      love.graphics.setColor(1, 0.97, 0.88, a)
      local sz = st[4] * math.max(1, h / 900)
      love.graphics.rectangle("fill", st[1] * w, st[2] * band, sz, sz)
    end
  end
  if (sky.clouds or 0) > 0.01 then
    local img = puffTexture()
    local t = sky.time or 0
    local col = sky.color or { 1, 1, 1 }
    local r = love.math.newRandomGenerator(11)
    local unit = w / 6
    for i = 1, 7 do
      local speed = (sky.speed or 6) * (0.6 + r:random() * 0.8) * (w / 720)
      local span = w + unit * 4
      local x = ((r:random() * span + t * speed) % span) - unit * 2
      local y = band * (0.12 + r:random() * 0.6)
      local s = unit * (0.7 + r:random() * 0.7)
      for k = 1, 5 do
        local ox, oy = (r:random() - 0.5) * s * 1.4, (r:random() - 0.5) * s * 0.3
        local ps = s * (0.45 + r:random() * 0.4)
        love.graphics.setColor(col[1], col[2], col[3], sky.clouds * 0.75)
        love.graphics.draw(img, x + ox - ps, y + oy - ps * 0.5, 0, ps * 2 / 16, ps / 16)
      end
    end
  end
  love.graphics.setColor(1, 1, 1, 1)
end

-- p = { target, cam (solved), view, proj, ground, groundX, groundY,
--       atlas, overlay, skyTop, skyBottom, fog, fogStart, fogEnd }
local function drawCharacters(pass)
  if Scene.npcActorDraw then
    local ok,owned=pcall(Scene.npcActorDraw,shader,Scene.npcActorRows or {},pass,Scene.npcActorFrame)
    if ok and owned==true then return end
    if not ok then
      Scene.npcActorError=tostring(owned)
      -- A direct owner may have already submitted part of its 3D pass.
      -- Never submit the native mesh on top of an errored direct pass.
      return
    end
  end
  drawMesh("actors")
end

function Scene.render(p)
  activeObstruction=nil
  if p.obstructionTarget and not p.roofOnlyReveal then
    local ok,key=pcall(selectObstruction,p);if ok then activeObstruction=key else Scene.obstructionError=tostring(key) end
  end
  Scene.obstructionKey=activeObstruction
  Scene.npcActorFrame=(Scene.npcActorFrame or 0)+1
  local w, h = p.target:getWidth(), p.target:getHeight()
  local depth = depthTarget(w, h)
  if not depth then return false end
  love.graphics.push("all")
  love.graphics.setCanvas({ p.target, depthstencil = depth })
  love.graphics.origin()
  love.graphics.setScissor()
  love.graphics.setShader()
  if love.graphics.setColorMask then love.graphics.setColorMask() end
  love.graphics.clear(p.skyBottom[1], p.skyBottom[2], p.skyBottom[3], 1, true, true)
  love.graphics.setDepthMode("always", false)
  love.graphics.setColor(1, 1, 1, 1)
  if not retroSky(p,w,h) then
    skyGradient(w, h, p.skyTop, p.skyBottom)
    skyDecor(w, h, p.sky)
  elseif p.sky and (p.sky.stars or 0)>0 then
    skyDecor(w,h,{stars=p.sky.stars,time=p.sky.time})
  end

  love.graphics.setShader(shader)
  local soil = ledgeSoilImage()
  send("uLedgeSoil", soil or white())
  send("uLedgeSoilOn", soil and 1 or 0)
  send("uMapMaskCount", 0)
  send("uMapClipOn", 0)
  send("uLocalUV", 0)
  send("uSilhouette", {0,0,0,0})
  send("uRevealOn",0)
  send("uRoofOnlyReveal",p.roofOnlyReveal and 1 or 0)
  send("uRoofFade",0)
  send("uRevealCount",#(p.revealTargets or {}))
  local reveal={}
  for i=1,6 do reveal[i]=(p.revealTargets or {})[i] or {0,0,0,1} end
  send("uRevealTargets",unpack(reveal))
  send("uKRef", math.max(1, p.cam and p.cam.dist or 500))
  send("uView", "row", p.view)
  do
    local za = p.cam and p.cam.za
    local hx, hy = za and za[1] or 0, za and za[2] or 1
    local l = math.sqrt(hx * hx + hy * hy)
    if l < 1e-6 then hx, hy, l = 0, 1, 1 end
    send("uBillN", { hx / l, hy / l })
  end
  send("uProj", "row", p.proj)
  send("uFog", { p.fog[1], p.fog[2], p.fog[3], p.fogStrength or 1 })
  send("uFogRange", { p.fogStart, p.fogEnd })
  send("uSeaMaskMode",0)
  send("uSeaStrength",p.seaStrength or 0)
  send("uSeaWorldOrigin",{0,0})
  send("uSeaEye",{p.cam.ex or 0,p.cam.ey or 0,p.cam.ez or 100})
  send("uSeaSkyTop",p.skyTop)
  send("uSeaSkyBottom",p.skyBottom)
  -- (never a light released under it: drawn without one instead of failing
  -- the whole frame)
  if lightImage and not pcall(lightImage.getWidth, lightImage) then
    lightImage, lightRect = nil, nil
    Scene.lostLight = (Scene.lostLight or 0) + 1
  end
  local lit = p.light ~= false and lightImage ~= nil
  send("uLight", lit and lightImage or white())
  send("uLightRect", lit and lightRect or { 0, 0, 1, 1 })
  send("uShadow", p.shadowTint or { 0.58, 0.62, 0.76 })
  send("uLit", lit and 1 or 0)
  local cloud = p.clouds
  send("uCloud", cloud and cloudTexture() or white())
  send("uCloudK", 1 / ((cloud and cloud.size) or 512))
  send("uCloudOn", 0)
  send("uStars", 0)
  send("uFoam", 0)
  send("uFalls", 0)
  local dk = p.dark
  send("uDark", dk and { dk[1], dk[2], dk[3], 1 } or { 0, 0, 0, 0 })
  send("uDarkWarm", (dk and p.warmFlash) and 1 or 0)
  send("uTint", p.tint or { 1, 1, 1 })
  send("uDesat", p.desat or 0)
  send("uBuildWin", 0)
  send("uNight", p.night or 0)
  send("uAtmosphere",0);send("uAtmosNight",0)
  -- (the bake is twice as tall when it carries the windows' mask)
  local winOn = 0
  if lit and lightRect and lightImage then
    local okH, ih = pcall(lightImage.getHeight, lightImage)
    if okH and ih >= math.floor(lightRect[4] / 4) * 2 - 1 then winOn = 1 end
  end
  send("uWinOn", winOn)
  send("uWinLife", p.windowLife or 0)
  send("uWinPhase", math.floor((love.timer and love.timer.getTime() or 0) / 900) % 64)
  send("uFountainFlow",0)
  send("uCaveWater",0)
  send("uTime", (love.timer and love.timer.getTime() or 0) % 1000)
  send("uGrassWind", 0)
  send("uRockLift", 0)
  send("uTimeV", (p.time or (love.timer and love.timer.getTime()) or 0) % 1000)
  send("uWindV", 0)
  send("uPartOn", 0)
  local newGround = p.newGround
  send("uNewGround", newGround or white())
  send("uNewGroundOn", newGround and 1 or 0)
  send("uStrictNativeGround", p.strictNativeGround and 1 or 0)
  send("uNewGroundRect", p.newGroundRect or { 0, 0,
    newGround and newGround:getWidth() or 1,
    newGround and newGround:getHeight() or 1 })

  if p.stage then
    local ok,err=pcall(function()
      send('uMirror',0);send('uMirrorV',0);send('uRefl',white());send('uReflOn',0);send('uScreen',{w,h})
      send('uWaterLvl',0);send('uWaterZ',0);send('uLocalUV',1);send('uShift',{0,0});send('uLit',0);send('uEdge',0)
      send('uNewGroundOn',0);send('uActors',0);send('uOrigin',{0,0});send('uSize',{1,1})
      love.graphics.setDepthMode('lequal',true)
      for _,b in ipairs(p.stage.batches) do
        send('uTerrain',b.water==1 and 1 or 0);send('uSeaMaskMode',b.water==1 and (p.stage.mask and 1 or 3) or 0)
        if p.stage.mask then send('uSeaMask',p.stage.mask) end
        send('uCutout',b.cut);send('uTex',b.tex);love.graphics.draw(b.mesh)
      end
      send('uTerrain',0);send('uSeaMaskMode',0);send('uActors',1);send('uCutout',.12);send('uTex',white())
      send('uSlot',{0,96,80})
      if Scene.npcActorDraw then Scene.npcActorDraw(shader,p.stageActors or {},'main',Scene.npcActorFrame) end
      love.graphics.setShader(shader)
      if p.stageDraw then p.stageDraw(shader) end
    end)
    love.graphics.setShader();love.graphics.setDepthMode();love.graphics.setCanvas();love.graphics.pop()
    if not ok then Scene.battleDrawError=tostring(err);return false end
    return true
  end
  -- reflections: first the scene mirrored in the water's plane, at half
  -- size, into its own canvas; the water samples it below
  send("uMirror", 0)
  send("uMirrorV", 0)
  local reflOn = false
  cullRect = p.cull
  if p.reflect and p.waterZ and terrainReady() then
    local rw, rh = math.max(1, math.floor(w / 2)), math.max(1, math.floor(h / 2))
    local rc, rd = reflTargets(rw, rh)
    if rc and rd then
      love.graphics.setCanvas({ rc, depthstencil = rd })
      love.graphics.clear(0, 0, 0, 0, true, true)
      send("uMirror", 1)
      send("uMirrorV", 1)
      send("uWaterZ", p.waterZ)
      send("uWaterLvl", p.waterZ)
      love.graphics.setDepthMode("lequal", true)
      send("uShift", { p.shiftX or 0, p.shiftY or 0 })
      send("uTex", p.ground)
      send("uOrigin", { p.groundX, p.groundY })
      send("uSize", { p.ground:getWidth(), p.ground:getHeight() })
      send("uEdge", 1)
      send("uCutout", -1)
      send("uTerrain", 1)
      send("uWindV", p.wind or 0)
      drawConnected(p)
      send("uWindV", 0)
      send("uTerrain", 0)
      send("uShift", { 0, 0 })
      if p.atlas then
        local wasLit = lit
        send("uLit", 0)
        send("uEdge", 0)
        send("uTex", p.atlas)
        send("uOrigin", { 0, 0 })
        send("uSize", { p.atlas:getWidth(), p.atlas:getHeight() })
        send("uCutout", 0.5)
        drawCharacters("reflection")
        send("uLit", wasLit and 1 or 0)
      end
      send("uMirror", 0)
      send("uMirrorV", 0)
      love.graphics.setCanvas({ p.target, depthstencil = depth })
      reflOn = true
      Scene.reflFrames = (Scene.reflFrames or 0) + 1
    end
  end
  send("uRefl", reflOn and reflCanvas or white())
  send("uReflOn", reflOn and (p.reflectStrength or 0.42) or 0)
  send("uScreen", { w, h })

  -- terrain
  love.graphics.setDepthMode("lequal", true)
  send("uShift", { p.shiftX or 0, p.shiftY or 0 })
  send("uTex", p.ground)
  send("uOrigin", { p.groundX, p.groundY })
  send("uSize", { p.ground:getWidth(), p.ground:getHeight() })
  send("uEdge", 1)
  send("uCutout", -1)
  send("uTerrain", 1)
  send("uWindV", p.wind or 0)
  local parts = p.parters
  if parts and #parts > 0 then
    local arr = {}
    for i = 1, 12 do
      local q = parts[i]
      arr[i] = q and { q[1], q[2], q[3], q[4] } or { 0, 0, 1, 0 }
    end
    send("uPartV", unpack(arr))
    send("uPartOn", 1)
  end
  if cloud then
    send("uCloudOn", cloud.strength or 0)
    send("uCloudXY", { cloud.x + (p.shiftX or 0), cloud.y + (p.shiftY or 0) })
  end
  send("uStars", p.sky and p.sky.stars or 0)
  send("uFoam", (lit and p.foam) and 1 or 0)
  send("uFalls", p.falls and 1 or 0)
  send("uWaterLvl", p.waterZ or -6)
  drawConnected(p)
  if p.showKantoMountains and mountainRenderer then
    love.graphics.push("all")
    local ok, err = pcall(mountainRenderer.draw, p)
    love.graphics.pop()
    love.graphics.setShader(shader)
    if not ok then Scene.mountainError = tostring(err) end
  end
  send("uNewGroundOn", newGround and 1 or 0)
  send("uPartOn", 0)
  send("uFoam", 0)
  send("uFalls", 0)
  send("uStars", 0)
  send("uCloudOn", 0)
  send("uWindV", 0)
  send("uTerrain", 0)
  send("uShift", { 0, 0 })
  send("uLit", 0)
  -- The low flat backdrop used the unmodified ROM capture. When an elevated
  -- surface occluded part of it, those old 2D tiles showed through the gaps.
  -- Use the *same* native PNG window for this background-only pass. 2 means
  -- allow base-ground replacement on the backdrop (all normal draws use 1).
  -- Test45: no redundant flat ROM map behind outdoor native FireRed terrain.
  -- That pass was the source of repeating tile carpets visible on camera turns.
  -- Keep it indoors/other Gen3 games, which have no replacement ground set.
  if not p.staticTerrain and not p.strictNativeGround then
    send("uNewGroundOn", newGround and 2 or 0)
    drawMesh("backdrop")
    send("uNewGroundOn", newGround and 1 or 0)
  end

  -- Draw the scenic filler after the old backdrop so the game's captured
  -- border artwork does not hide it.  The texture has zero alpha on ALL
  -- 37 authentic map footprints: only outside-map pixels can be affected.
  -- This pass writes no depth and cannot modify gameplay collision/actors.
  if p.worldFiller then
    -- Test40 drew filler with depth ALWAYS *after* live terrain, so its
    -- raised polygons could paint over the map as the camera rotated.
    love.graphics.setDepthMode("lequal", false)
    send("uTex", p.worldFiller)
    send("uOrigin", { 0, 0 })
    send("uSize", { p.worldFiller:getWidth(), p.worldFiller:getHeight() })
    send("uShift", { 0, 0 })
    send("uNewGroundOn", 0)
    send("uTerrain", 0)
    send("uCutout", 0.5)
    send("uEdge", 0)
    send("uLit", 0)
    drawMesh("worldFiller")
    send("uNewGroundOn", newGround and 1 or 0)
  end

  send("uEdge", 0)
  -- footprints (footprints.lua): pressed into the ground, under everything
  if (meshes.prints and meshes.prints.count or 0) > 0 then
    love.graphics.setDepthMode("lequal", false)
    send("uTex", printTexture())
    send("uOrigin", { 0, 0 })
    send("uSize", { 8, 8 })
    send("uCutout", 0.01)
    drawMesh("prints")
  end
  -- the wake behind a swimmer: foam, lit (at night the day's tint made it
  -- the colour of the water around it)
  -- (no depth test: on the phone it lost to the water's surface however
  -- high it floated -- 98 ripples alive, none on screen.  It lies flat on
  -- open water and fades within two seconds; the characters drawn after
  -- it still stand in front)
  if (meshes.wakes and meshes.wakes.count or 0) > 0 then
    love.graphics.setDepthMode("always", false)
    send("uTex", printTexture())
    send("uOrigin", { 0, 0 })
    send("uSize", { 8, 8 })
    send("uCutout", 0.01)
    local t = p.tint or { 1, 1, 1 }
    send("uTint", { t[1] + (1 - t[1]) * 0.55, t[2] + (1 - t[2]) * 0.55, t[3] + (1 - t[3]) * 0.55 })
    drawMesh("wakes")
    send("uTint", t)
  end
  -- blob shadows: depth-tested, never written, so they cannot hide a sprite
  if p.shadows ~= false then
    love.graphics.setDepthMode("lequal", false)
    send("uTex", shadowTexture())
    send("uOrigin", { 0, 0 })
    send("uSize", { 16, 8 })
    send("uCutout", 0.01)
    drawMesh("shadows")
  end

  -- characters
  if p.atlas then
    love.graphics.setDepthMode("lequal", true)
    send("uTex", p.atlas)
    send("uOrigin", { 0, 0 })
    send("uSize", { p.atlas:getWidth(), p.atlas:getHeight() })
    send("uCutout", 0.5)
    send("uSlot", p.slot or { 0, 96, 80 })
    send("uActors", 1)
    -- No native sprite X-ray pass. The external GLB adapter intercepts the
    -- ordinary actor draw and draws the player's actual animated geometry.
    if cloud then
      send("uCloudOn", cloud.strength or 0)
      send("uCloudXY", { cloud.x, cloud.y })
    end
    drawCharacters("main")
    send("uCloudOn", 0)
    send("uActors", 0)
  end

  -- Ranch overworld pass is independent of the battle camera and never runs
  -- while the native battle presentation owns the scene.
  if Scene.ranchOverworldDraw and not Scene.battleDraw then
    local ok, err = pcall(Scene.ranchOverworldDraw, shader)
    if not ok then Scene.ranchOverworldError = tostring(err) end
    love.graphics.setShader(shader)
    send("uActors", 0)
    send("uLocalUV", 0)
    send("uShift", {0,0})
    send("uLit", lit and 1 or 0)
    send("uCloudOn", 0)
  end

  -- Explicit external battle actor pass, using this scene's camera/depth.
  if Scene.battleDraw then
    local ok, err = pcall(Scene.battleDraw, shader)
    if not ok then Scene.battleDrawError = tostring(err) end
    love.graphics.setShader(shader)
    send("uActors", 0)
    send("uLocalUV", 0)
    send("uShift", {0,0})
    send("uLit", lit and 1 or 0)
    send("uCloudOn", 0)
  end

  -- Shared shafts and halos, after opaque actors so light respects depth.
  -- No geometry or GPU allocations occur in this pass.
  if p.staticTerrain then
    love.graphics.setDepthMode("lequal",false)
    love.graphics.setBlendMode("add")
    send("uAtmosNight",p.lampNight or 0);send("uLocalUV",1)
    send("uOrigin",{0,0});send("uSize",{1,1});send("uTex",white())
    send("uMapClipOn",0);send("uMapMaskCount",0)
    send("uActors",0);send("uTerrain",0);send("uPartOn",0);send("uWindV",0)
    send("uRockLift",0);send("uRevealOn",0);send("uRoofFade",0)
    local function effects(e,sx,sy)
      send("uShift",{sx,sy})
      local c=p.cull
      for _,b in ipairs(e.foliage or {}) do
        if b.atmosphere and (b.atmosphere~=3 or (p.night or 0)>.01)
          and (not c or (b.x1+sx>=c[1]-80 and b.x0+sx<=c[3]+80 and b.y1+sy>=c[2]-80 and b.y0+sy<=c[4]+80)) then
          send("uAtmosphere",b.atmosphere);love.graphics.draw(b.mesh)
        end
      end
    end
    effects(p.staticTerrain,0,0)
    for _,n in ipairs(p.connected or {}) do effects(n.entry,n.sx,n.sy) end
    send("uAtmosphere",0);send("uAtmosNight",0);send("uLocalUV",0);send("uShift",{0,0})
    love.graphics.setBlendMode("alpha")
  end

  -- chimneys and their smoke (smoke.lua): the stacks solid, in the day's
  -- light; the puffs soft, hidden by what stands in front, hiding nothing
  local nc = meshes.chimneys and meshes.chimneys.count or 0
  local np = meshes.puffs and meshes.puffs.count or 0
  if nc > 0 or np > 0 then
    send("uTex", white())
    send("uOrigin", { 0, 0 })
    send("uSize", { 1, 1 })
    send("uCutout", -1)
    send("uEdge", 0)
    send("uTint", p.tint or { 1, 1, 1 })
    send("uDesat", p.desat or 0)
    if nc > 0 then
      love.graphics.setDepthMode("lequal", true)
      drawMesh("chimneys")
    end
    if np > 0 then
      love.graphics.setDepthMode("lequal", false)
      local t = p.tint or { 1, 1, 1 }
      -- (lifted toward white more than the ground: grey smoke in moonlight
      -- otherwise matched the blue-grey streets under it)
      send("uTint", { t[1] + (1 - t[1]) * 0.6, t[2] + (1 - t[2]) * 0.6, t[3] + (1 - t[3]) * 0.6 })
      send("uDesat", (p.desat or 0) * 0.4)
      send("uTex", puffTexture())
      send("uSize", { 16, 16 })
      drawMesh("puffs")
    end
  end

  -- Ship smoke and wake use the existing 16x16 soft puff texture; no asset duplicate.
  if p.anne and p.anne.visible and p.staticTerrain then
    local sv,si={},{}
    local function add(entry,sx,sy,a)
      if not entry or not entry.shipSite then return end
      local site=entry.shipSite
      local q={x=site.x+(sx or 0),y=site.y+(sy or 0),z=site.z,sea=site.sea,scale=site.scale}
      local v,i=Anne.particles(q,a,p.anneTime or 0,p.cam)
      local n=#sv;for _,r in ipairs(v) do sv[#sv+1]=r end
      for _,r in ipairs(i) do si[#si+1]=r+n end
    end
    add(p.staticTerrain,0,0,p.anne)
    for _,n in ipairs(p.connected or {}) do add(n.entry,n.sx,n.sy,{visible=true,active=false}) end
    if #sv>0 then
      fill('annePuffs',sv,#sv,si,#si)
      love.graphics.setDepthMode('lequal',false)
      love.graphics.setBlendMode('alpha')
      send('uTerrain',0);send('uLocalUV',0);send('uLit',0);send('uEdge',0)
      send('uCutout',-1);send('uShift',{0,0});send('uOrigin',{0,0});send('uSize',{16,16})
      send('uTex',puffTexture());send('uTint',p.tint or {1,1,1});send('uDesat',p.desat or 0)
      drawMesh('annePuffs')
    end
  end

  -- Native cell separator, light only; no script or machine collision edits.
  if p.storyEvent then
    local sv,si=StoryEvents.particles(p.storyEvent,p.cam)
    if #sv>0 then
      fill('storyPuffs',sv,#sv,si,#si)
      love.graphics.setDepthMode('lequal',false);love.graphics.setBlendMode('alpha')
      send('uTerrain',0);send('uActors',0);send('uLocalUV',0);send('uLit',0);send('uEdge',0)
      send('uCutout',-1);send('uShift',{0,0});send('uOrigin',{0,0});send('uSize',{16,16})
      send('uTex',puffTexture());send('uTint',p.tint or {1,1,1});send('uDesat',p.desat or 0)
      drawMesh('storyPuffs')
    end
  end

  -- Native puzzle visuals: reuse existing particle texture and depth pass.
  if p.puzzleVisual then
    local sv,si=PuzzleVisuals.particles(p.puzzleVisual,p.cam)
    if #sv>0 then
      fill('puzzlePuffs',sv,#sv,si,#si)
      love.graphics.setDepthMode('lequal',false);love.graphics.setBlendMode('alpha')
      send('uTerrain',0);send('uActors',0);send('uLocalUV',0);send('uLit',0);send('uEdge',0)
      send('uCutout',-1);send('uShift',{0,0});send('uOrigin',{0,0});send('uSize',{16,16})
      send('uTex',puffTexture());send('uTint',p.tint or {1,1,1});send('uDesat',p.desat or 0)
      drawMesh('puzzlePuffs')
    end
  end

  -- weather (weather3d.lua): falling through the scene, hidden behind what
  -- stands in front of it, never hiding anything itself
  if (meshes.weather and meshes.weather.count or 0) > 0 then
    love.graphics.setDepthMode("lequal", false)
    send("uTex", white())
    send("uOrigin", { 0, 0 })
    send("uSize", { 1, 1 })
    send("uCutout", -1)
    -- flakes and drops catch more light than the ground they fall on: at
    -- night they would vanish into it otherwise
    local t = p.tint or { 1, 1, 1 }
    send("uTint", { t[1] + (1 - t[1]) * 0.45, t[2] + (1 - t[2]) * 0.45, t[3] + (1 - t[3]) * 0.45 })
    send("uDesat", (p.desat or 0) * 0.5)
    drawMesh("weather")
  end

  -- critters (critters.lua): birds in the day's light, fireflies glowing
  -- (added to what is behind them, untinted by the night)
  local nb = meshes.birds and meshes.birds.count or 0
  local nf = meshes.flies and meshes.flies.count or 0
  if nb > 0 or nf > 0 then
    love.graphics.setDepthMode("lequal", false)
    send("uTex", white())
    send("uOrigin", { 0, 0 })
    send("uSize", { 1, 1 })
    send("uCutout", -1)
    if nb > 0 then
      send("uTint", p.tint or { 1, 1, 1 })
      send("uDesat", p.desat or 0)
      drawMesh("birds")
    end
    if nf > 0 then
      send("uTint", { 1, 1, 1 })
      send("uDesat", 0)
      send("uTex", glowTexture())
      send("uSize", { 16, 16 })
      love.graphics.setBlendMode("add")
      drawMesh("flies")
      love.graphics.setBlendMode("alpha")
    end
  end

  -- cave dust and drips: blended over what is behind, in the cave's light
  -- (the Flash darkness falls on them too)
  if (meshes.cavefx and meshes.cavefx.count or 0) > 0 then
    love.graphics.setDepthMode("lequal", false)
    send("uTex", glowTexture())
    send("uOrigin", { 0, 0 })
    send("uSize", { 16, 16 })
    send("uCutout", -1)
    send("uTint", { 1, 1, 1 })
    send("uDesat", 0)
    love.graphics.setBlendMode("alpha")
    drawMesh("cavefx")
  end

  -- waterfall mist and spray: the same soft glows, blended over the scene
  if (meshes.fallsfx and meshes.fallsfx.count or 0) > 0 then
    love.graphics.setDepthMode("lequal", false)
    send("uTex", glowTexture())
    send("uOrigin", { 0, 0 })
    send("uSize", { 16, 16 })
    send("uCutout", -1)
    send("uTint", { 1, 1, 1 })
    send("uDesat", 0)
    love.graphics.setBlendMode("alpha")
    drawMesh("fallsfx")
  end

  -- engine OAM layer (emotes, field-move sprites): always on top, untinted
  send("uTint", { 1, 1, 1 })
  send("uDesat", 0)
  send("uNight", 0)
  if p.overlay then
    love.graphics.setDepthMode("always", false)
    send("uTex", p.overlay)
    send("uOrigin", { 0, 0 })
    send("uSize", { p.overlay:getWidth(), p.overlay:getHeight() })
    send("uCutout", 0.02)
    drawMesh("overlay")
  end

  love.graphics.setShader()
  love.graphics.setDepthMode()
  love.graphics.setCanvas()
  love.graphics.pop()
  return true
end

-- Distance blur, applied while the finished 3D picture is copied (and
-- upscaled) to the screen-size canvas: sharp in the lower part of the
-- screen, growing softer toward the top, where the camera looks furthest
-- away -- the "miniature" look.  Rows below the band take one texture read,
-- rows inside it seventeen.
local BLUR = [[
uniform vec2 uTexel;    // 1 / source size
uniform float uRadius;  // blur radius in source pixels at the very top
uniform float uStart;   // screen fraction from the top where blur begins

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 sc) {
  float t = clamp((uStart - uv.y) / uStart, 0.0, 1.0);
  float r = uRadius * t * t;
  if (r < 0.75) return Texel(tex, uv) * color;
  vec4 sum = Texel(tex, uv) * 2.0;
  vec2 d = vec2(r, 0.0);
  const float c = 0.70710678;
  for (int i = 0; i < 8; i++) {
    sum += Texel(tex, uv + d * uTexel);
    sum += Texel(tex, uv + d * 0.5 * uTexel);
    d = vec2(d.x * c - d.y * c, d.x * c + d.y * c); // next 45 degrees
  }
  return (sum / 18.0) * color;
}
]]
local blurShader, blurErr

function Scene.blurShader()
  if blurShader or blurErr then return blurShader end
  local ok, sh = pcall(love.graphics.newShader, BLUR)
  if ok then blurShader = sh else blurErr = tostring(sh) end
  return blurShader
end

-- N64 / CRT finishing pass, applied while the finished 3D picture is copied
-- to the screen-size canvas.  Order: colour depth + ordered dither first,
-- then the CRT (scanlines, aperture mask, vignette, slight curve).
local RETRO = [[
uniform float uCell;    // output px per rendered px (dither / scanline grain)
uniform float uDither;  // 1 = 15-bit colour with a 4x4 ordered dither
uniform float uCrt;     // 0 off, 1 light, 2 strong
uniform float uFlatScreen; // mobile: no barrel warp or black rounded borders

float bayer2(vec2 a) { a = floor(a); return fract(a.x / 2.0 + a.y * a.y * 0.75); }
float bayer4(vec2 a) { return bayer2(0.5 * a) * 0.25 + bayer2(a); }

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 sc) {
  vec2 p = uv;
  float edge = 1.0;
  if (uCrt > 0.0 && uFlatScreen < 0.5) {
    vec2 c = p * 2.0 - 1.0;
    c *= 1.0 + 0.045 * smoothstep(1.0,2.0,uCrt) * dot(c, c);
    p = c * 0.5 + 0.5;
    edge = step(0.0, p.x) * step(p.x, 1.0) * step(0.0, p.y) * step(p.y, 1.0);
  }
  vec3 rgb = Texel(tex, clamp(p, 0.0, 1.0)).rgb;
  if (uDither > 0.0) {
    float cell = max(1.0, uCell);
    float d = bayer4(floor(sc / cell));
    rgb = mix(rgb, floor(rgb * 31.0 + d) / 31.0, clamp(uDither,0.0,1.0));
  }
  if (uCrt > 0.0) {
    float k = clamp(uCrt * 0.5,0.0,1.0);
    float pitch = max(2.0, uCell);
    float scan = 0.5 + 0.5 * cos(6.2831853 * sc.y / pitch);
    rgb *= 1.0 - 0.34 * k * (1.0 - scan);
    float m = mod(floor(sc.x), 3.0);
    vec3 mask = vec3(m < 1.0 ? 1.0 : 0.88, (m >= 1.0 && m < 2.0) ? 1.0 : 0.88, m >= 2.0 ? 1.0 : 0.88);
    rgb *= mix(vec3(1.0), mask, 0.55 * k);
    vec2 v = uv * 2.0 - 1.0;
    rgb *= 1.0 - 0.22 * k * dot(v, v);
    rgb *= 1.0 + 0.10 * k;
  }
  return vec4(rgb * edge, 1.0) * color;
}
]]
local retroShader, retroErr
function Scene.retroShader()
  if retroShader or retroErr then return retroShader end
  local ok, sh = pcall(love.graphics.newShader, RETRO)
  if ok then retroShader = sh else retroErr = tostring(sh) end
  return retroShader
end

function Scene.release()
  for k,b in pairs(ferryMeshes) do if b then Scene.releaseFoliageBatches(b) end;ferryMeshes[k]=nil end
  for k,b in pairs(liveRockMeshes) do Scene.releaseFoliageBatches(b);liveRockMeshes[k]=nil end
  worldFillerKey = nil
  -- Saved terrain and foliage are distinct graphics resources even when not active.
  releaseFoliage()
  for mesh in pairs(keptFoliage) do
    if mesh then pcall(mesh.release, mesh) end
    keptFoliage[mesh] = nil
  end
  for mesh in pairs(keptTerrain) do
    if mesh then pcall(mesh.release, mesh) end
  end
  for key, image in pairs(foliageTextures) do
    if image.release then pcall(image.release, image) end
    foliageTextures[key] = nil
  end
  for _, m in pairs(meshes) do
    if m.mesh and not keptTerrain[m.mesh] then pcall(m.mesh.release, m.mesh) end
  end
  for mesh in pairs(keptTerrain) do keptTerrain[mesh] = nil end
  meshes = {}
  if depthCanvas then depthCanvas:release() end
  depthCanvas = nil
  Scene.setLight(nil)
  for image in pairs(keptLight) do
    if image then pcall(image.release, image) end
    keptLight[image] = nil
  end
end

return Scene
