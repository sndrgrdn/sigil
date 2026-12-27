// Build a forged dark-obsidian and arterial-garnet 3D Sigil seal in Baku (Blender 5.3).
import bpy from 'bpy';
import { Vector } from 'mathutils';

const D = bpy.data;
const C = bpy.context;

await ba.session.reset({ width: 1600, height: 1600, fps: 60 });

const scene = C.scene;
scene.render.engine = 'CYCLES';
scene.cycles.device = 'GPU';
scene.cycles.samples = 160;
scene.cycles.use_denoising = true;
scene.render.film_transparent = true;
scene.view_settings.view_transform = 'AgX';
scene.view_settings.look = 'AgX - Punchy';
scene.view_settings.exposure = 0.1;

const world = scene.world || D.worlds.new('World');
scene.world = world;
world.use_nodes = true;
const bg = world.node_tree.nodes.get('Background');
if (bg) {
  bg.inputs[0].default_value = [0.005, 0.005, 0.005, 1.0];
  bg.inputs[1].default_value = 0.30;
}

function addBevel(obj, width, segments = 3) {
  const m = obj.modifiers.new('Bevel', 'BEVEL');
  m.width = width;
  m.segments = segments;
  m.limit_method = 'ANGLE';
  m.angle_limit = 0.52;
  return m;
}

function setSmooth(obj) {
  for (const p of obj.data.polygons) p.use_smooth = true;
}

function makeForgedObsidian(name, baseVal = 0.022, roughBase = 0.30, bumpStrength = 0.14, metallic = 0.88) {
  const mat = D.materials.new(name);
  mat.use_nodes = true;
  const nt = mat.node_tree;
  const nodes = nt.nodes;
  const links = nt.links;
  const bsdf = nodes.get('Principled BSDF');
  bsdf.inputs['Metallic'].default_value = metallic;
  bsdf.inputs['Coat Weight'].default_value = 0.22;
  bsdf.inputs['Coat Roughness'].default_value = 0.16;

  const texCoord = nodes.new('ShaderNodeTexCoord');
  const noise1 = nodes.new('ShaderNodeTexNoise');
  noise1.inputs['Scale'].default_value = 18.0;
  noise1.inputs['Detail'].default_value = 10.0;
  noise1.inputs['Roughness'].default_value = 0.65;

  const vor = nodes.new('ShaderNodeTexVoronoi');
  vor.feature = 'DISTANCE_TO_EDGE';
  vor.inputs['Scale'].default_value = 9.5;

  const mixTex = nodes.new('ShaderNodeMix');
  mixTex.data_type = 'FLOAT';
  mixTex.inputs['Factor'].default_value = 0.38;

  const colRamp = nodes.new('ShaderNodeValToRGB');
  colRamp.color_ramp.elements[0].position = 0.15;
  colRamp.color_ramp.elements[0].color = [baseVal * 0.55, baseVal * 0.54, baseVal * 0.52, 1.0];
  colRamp.color_ramp.elements[1].position = 0.85;
  colRamp.color_ramp.elements[1].color = [baseVal * 2.15, baseVal * 2.05, baseVal * 1.95, 1.0];

  const roughRamp = nodes.new('ShaderNodeValToRGB');
  roughRamp.color_ramp.elements[0].position = 0.2;
  roughRamp.color_ramp.elements[0].color = [roughBase * 0.62, roughBase * 0.62, roughBase * 0.62, 1.0];
  roughRamp.color_ramp.elements[1].position = 0.85;
  roughRamp.color_ramp.elements[1].color = [Math.min(0.68, roughBase * 1.55), Math.min(0.68, roughBase * 1.55), Math.min(0.68, roughBase * 1.55), 1.0];

  const bump = nodes.new('ShaderNodeBump');
  bump.inputs['Strength'].default_value = bumpStrength;
  bump.inputs['Distance'].default_value = 0.008;

  links.new(texCoord.outputs['Object'], noise1.inputs['Vector']);
  links.new(texCoord.outputs['Object'], vor.inputs['Vector']);
  links.new(noise1.outputs['Fac'], mixTex.inputs['A']);
  links.new(vor.outputs['Distance'], mixTex.inputs['B']);
  links.new(mixTex.outputs['Result'], colRamp.inputs['Fac']);
  links.new(mixTex.outputs['Result'], roughRamp.inputs['Fac']);
  links.new(mixTex.outputs['Result'], bump.inputs['Height']);
  links.new(colRamp.outputs['Color'], bsdf.inputs['Base Color']);
  links.new(roughRamp.outputs['Color'], bsdf.inputs['Roughness']);
  links.new(bump.outputs['Normal'], bsdf.inputs['Normal']);
  return mat;
}

// Deep arterial blood-enamel (kept under AgX desaturation threshold so it stays rich crimson, never pink).
function makeBloodEnamel(name, emitStrength = 0.55) {
  const mat = D.materials.new(name);
  mat.use_nodes = true;
  const bsdf = mat.node_tree.nodes.get('Principled BSDF');
  bsdf.inputs['Base Color'].default_value = [0.42, 0.004, 0.012, 1.0];
  bsdf.inputs['Metallic'].default_value = 0.25;
  bsdf.inputs['Roughness'].default_value = 0.06;
  bsdf.inputs['Coat Weight'].default_value = 1.0;
  bsdf.inputs['Coat Roughness'].default_value = 0.02;
  bsdf.inputs['Emission Color'].default_value = [0.72, 0.005, 0.016, 1.0];
  bsdf.inputs['Emission Strength'].default_value = emitStrength;
  return mat;
}

// Faceted blood-garnet gemstone core: deep glossy ruby-obsidian with subtle internal arterial ember.
function makeGarnetCore(name) {
  const mat = D.materials.new(name);
  mat.use_nodes = true;
  const bsdf = mat.node_tree.nodes.get('Principled BSDF');
  bsdf.inputs['Base Color'].default_value = [0.58, 0.005, 0.015, 1.0];
  bsdf.inputs['Metallic'].default_value = 0.12;
  bsdf.inputs['Roughness'].default_value = 0.04;
  bsdf.inputs['IOR'].default_value = 1.80;
  bsdf.inputs['Transmission Weight'].default_value = 0.45;
  bsdf.inputs['Coat Weight'].default_value = 1.0;
  bsdf.inputs['Coat Roughness'].default_value = 0.015;
  bsdf.inputs['Emission Color'].default_value = [0.75, 0.006, 0.018, 1.0];
  bsdf.inputs['Emission Strength'].default_value = 0.42;
  return mat;
}

const matObsidian = makeForgedObsidian('ForgedObsidian', 0.024, 0.28, 0.16, 0.88);
const matBackplate = makeForgedObsidian('RecessedSlate', 0.011, 0.44, 0.12, 0.65);
const matGunmetal = makeForgedObsidian('MachinedGunmetal', 0.052, 0.21, 0.08, 0.92);
const matCrimson = makeBloodEnamel('ArterialCrimson', 0.70);
const matCrimsonSubtle = makeBloodEnamel('VenousGlow', 0.32);
const matGarnet = makeGarnetCore('GarnetCore');

const root = D.objects.new('SigilRoot', null);
scene.collection.objects.link(root);
root.rotation_euler = [0.14, -0.14, 0.0];

function attach(obj, mat) {
  if (mat) obj.data.materials.append(mat);
  obj.parent = root;
  return obj;
}

async function makeRing(name, rOut, rIn, depth, segs, zCenter, mat, bevelW = 0.016) {
  const mesh = D.meshes.new(name + 'Mesh');
  const ob = D.objects.new(name, mesh);
  scene.collection.objects.link(ob);
  const hz = depth * 0.5;
  const pos = new Float32Array(segs * 4 * 3);
  for (let i = 0; i < segs; i++) {
    const a = (i / segs) * Math.PI * 2;
    const ca = Math.cos(a), sa = Math.sin(a);
    const b = i * 4;
    pos[(b + 0) * 3 + 0] = rOut * ca; pos[(b + 0) * 3 + 1] = rOut * sa; pos[(b + 0) * 3 + 2] = zCenter + hz;
    pos[(b + 1) * 3 + 0] = rOut * ca; pos[(b + 1) * 3 + 1] = rOut * sa; pos[(b + 1) * 3 + 2] = zCenter - hz;
    pos[(b + 2) * 3 + 0] = rIn * ca;  pos[(b + 2) * 3 + 1] = rIn * sa;  pos[(b + 2) * 3 + 2] = zCenter - hz;
    pos[(b + 3) * 3 + 0] = rIn * ca;  pos[(b + 3) * 3 + 1] = rIn * sa;  pos[(b + 3) * 3 + 2] = zCenter + hz;
  }
  const fverts = new Int32Array(segs * 4 * 4);
  const fsizes = new Int32Array(segs * 4);
  let k = 0, fi = 0;
  for (let i = 0; i < segs; i++) {
    const j = (i + 1) % segs;
    const a = i * 4, b = j * 4;
    fverts[k++] = a + 0; fverts[k++] = a + 1; fverts[k++] = b + 1; fverts[k++] = b + 0; fsizes[fi++] = 4;
    fverts[k++] = a + 1; fverts[k++] = a + 2; fverts[k++] = b + 2; fverts[k++] = b + 1; fsizes[fi++] = 4;
    fverts[k++] = a + 2; fverts[k++] = a + 3; fverts[k++] = b + 3; fverts[k++] = b + 2; fsizes[fi++] = 4;
    fverts[k++] = a + 3; fverts[k++] = a + 0; fverts[k++] = b + 0; fverts[k++] = b + 3; fsizes[fi++] = 4;
  }
  await bulk.mesh_upload({ object: ob.name, positions: pos, face_vertices: fverts, face_sizes: fsizes });
  setSmooth(ob);
  if (bevelW > 0) addBevel(ob, bevelW, 3);
  return attach(ob, mat);
}

// 0. Recessed dark obsidian forged backplate disc (gives physical depth and catches cast shadows).
bpy.ops.mesh.primitive_cylinder_add({ vertices: 96, radius: 0.90, depth: 0.08, location: [0, 0, -0.09] });
const backplate = C.active_object;
backplate.name = 'ObsidianBackplate';
setSmooth(backplate);
addBevel(backplate, 0.015, 2);
attach(backplate, matBackplate);

// Subtle stepped recessed lathe rings on the backplate.
await makeRing('BackGrooveA', 0.77, 0.74, 0.04, 80, -0.04, matObsidian, 0.005);
await makeRing('BackGrooveB', 0.41, 0.38, 0.04, 64, -0.04, matObsidian, 0.005);

// 1. Primary outer forged obsidian armor ring + machined crown.
await makeRing('OuterArmor', 1.04, 0.84, 0.25, 96, 0.0, matObsidian, 0.022);
await makeRing('OuterCrown', 0.98, 0.87, 0.31, 96, 0.02, matGunmetal, 0.016);

// 2. Thin recessed venous crimson ring tucked inside the outer armor bevel.
await makeRing('CrimsonChannel', 0.845, 0.822, 0.09, 96, 0.04, matCrimsonSubtle, 0.004);

// 3. Eight radial armored lugs / notch clasps around the perimeter.
for (let i = 0; i < 8; i++) {
  const isCardinal = i % 2 === 0;
  const ang = (i / 8) * Math.PI * 2;
  const r = isCardinal ? 0.95 : 0.97;
  bpy.ops.mesh.primitive_cube_add({ size: 1.0, location: [Math.cos(ang) * r, Math.sin(ang) * r, isCardinal ? 0.05 : 0.01] });
  const lug = C.active_object;
  lug.name = isCardinal ? `CardinalClasp_${i}` : `InterClasp_${i}`;
  lug.scale = isCardinal ? [0.23, 0.13, 0.36] : [0.15, 0.075, 0.28];
  lug.rotation_euler = [0, 0, ang];
  bpy.ops.object.transform_apply({ scale: true });
  setSmooth(lug);
  addBevel(lug, 0.014, 3);
  attach(lug, isCardinal ? matGunmetal : matObsidian);

  if (isCardinal) {
    bpy.ops.mesh.primitive_cube_add({ size: 1.0, location: [Math.cos(ang) * 0.94, Math.sin(ang) * 0.94, 0.18] });
    const slit = C.active_object;
    slit.name = `CardinalVein_${i}`;
    slit.scale = [0.15, 0.020, 0.045];
    slit.rotation_euler = [0, 0, ang];
    bpy.ops.object.transform_apply({ scale: true });
    addBevel(slit, 0.004, 2);
    attach(slit, matCrimson);
  }
}

// 4. Inner precision astrolabe ring + subtle arterial inner edge + radial spokes connecting to outer armor.
await makeRing('InnerRing', 0.65, 0.56, 0.17, 80, 0.05, matGunmetal, 0.014);
await makeRing('InnerCrimsonRim', 0.564, 0.548, 0.08, 80, 0.07, matCrimson, 0.003);

for (let i = 0; i < 16; i++) {
  if (i % 4 === 0) continue;
  const ang = (i / 16) * Math.PI * 2;
  const r = 0.745;
  bpy.ops.mesh.primitive_cube_add({ size: 1.0, location: [Math.cos(ang) * r, Math.sin(ang) * r, 0.01] });
  const pin = C.active_object;
  pin.name = `TickPin_${i}`;
  pin.scale = [0.20, 0.026, 0.09];
  pin.rotation_euler = [0, 0, ang];
  bpy.ops.object.transform_apply({ scale: true });
  addBevel(pin, 0.005, 2);
  attach(pin, matObsidian);
}

// 5. Interlocking dual square command-sigil frames (0 deg and 45 deg rotated).
function buildSquareFrame(name, halfOuter, halfInner, depth, zCenter, rotZ, mat) {
  const w = halfOuter - halfInner;
  const bars = [
    { loc: [0, halfOuter - w * 0.5, zCenter], sc: [halfOuter * 2, w, depth] },
    { loc: [0, -(halfOuter - w * 0.5), zCenter], sc: [halfOuter * 2, w, depth] },
    { loc: [halfOuter - w * 0.5, 0, zCenter], sc: [w, halfOuter * 2, depth] },
    { loc: [-(halfOuter - w * 0.5), 0, zCenter], sc: [w, halfOuter * 2, depth] },
  ];
  const empty = D.objects.new(name, null);
  scene.collection.objects.link(empty);
  empty.rotation_euler = [0, 0, rotZ];
  empty.parent = root;
  bars.forEach((b, idx) => {
    bpy.ops.mesh.primitive_cube_add({ size: 1.0, location: b.loc });
    const bar = C.active_object;
    bar.name = `${name}_Bar_${idx}`;
    bar.scale = b.sc;
    bpy.ops.object.transform_apply({ scale: true });
    setSmooth(bar);
    addBevel(bar, 0.011, 3);
    bar.data.materials.append(mat);
    bar.parent = empty;
  });
}

buildSquareFrame('SigilFrameA', 0.55, 0.46, 0.14, 0.08, 0.0, matObsidian);
buildSquareFrame('SigilFrameB', 0.55, 0.46, 0.14, 0.02, Math.PI / 4, matGunmetal);

// 6. Four structural mounting bridges physically anchoring SigilFrameA corners to the central garnet bezel!
for (let i = 0; i < 4; i++) {
  const ang = (i / 4) * Math.PI * 2 + Math.PI / 4;
  // From r=0.22 (core bezel) to r=0.68 (inner corners of SigilFrameA at sqrt(2)*0.48 = 0.68)
  const rMid = 0.44;
  bpy.ops.mesh.primitive_cube_add({ size: 1.0, location: [Math.cos(ang) * rMid, Math.sin(ang) * rMid, 0.09] });
  const claw = C.active_object;
  claw.name = `CoreBridge_${i}`;
  claw.scale = [0.46, 0.048, 0.11];
  claw.rotation_euler = [0, 0, ang];
  bpy.ops.object.transform_apply({ scale: true });
  setSmooth(claw);
  addBevel(claw, 0.008, 2);
  attach(claw, matGunmetal);
}

// Small forged obsidian collet ring seating the central garnet core.
await makeRing('CoreCollet', 0.285, 0.235, 0.14, 48, 0.09, matObsidian, 0.010);

// 7. Central faceted deep-garnet blood crystal.
bpy.ops.mesh.primitive_ico_sphere_add({ subdivisions: 1, radius: 0.245, location: [0, 0, 0.12] });
const core = C.active_object;
core.name = 'CrimsonCore';
core.scale = [1.0, 1.0, 0.68];
core.rotation_euler = [0.18, 0.15, Math.PI / 8];
bpy.ops.object.transform_apply({ scale: true });
for (const p of core.data.polygons) p.use_smooth = false;
addBevel(core, 0.007, 2);
attach(core, matGarnet);

// --- Dramatic Studio Lighting ---
function addAreaLight(name, loc, target, energy, sizeX, sizeY, color) {
  const ld = D.lights.new(name, 'AREA');
  ld.shape = 'RECTANGLE';
  ld.size = sizeX;
  ld.size_y = sizeY;
  ld.energy = energy;
  ld.color = color;
  const lo = D.objects.new(name, ld);
  scene.collection.objects.link(lo);
  lo.location = loc;
  lo.rotation_euler = Vector(target).sub(Vector(loc)).to_track_quat('-Z', 'Y').to_euler();
  return lo;
}

addAreaLight('KeyLight', [-3.0, 2.4, 3.2], [0, 0, 0.05], 460, 2.8, 1.5, [0.98, 0.96, 0.93]);
addAreaLight('RimLight', [3.4, 2.0, 1.8], [0, 0, 0.05], 380, 1.9, 0.85, [1.0, 0.98, 0.95]);
addAreaLight('CrimsonBounce', [0.8, -3.1, 1.1], [0, 0, 0.05], 210, 2.5, 1.0, [0.95, 0.05, 0.11]);
addAreaLight('CoreAccent', [-0.6, 0.6, 2.2], [0, 0, 0.12], 55, 0.8, 0.8, [1.0, 0.95, 0.92]);

// --- Camera (generous framing margin so nothing clips!) ---
const camData = D.cameras.new('HeroCam');
camData.lens = 85;
camData.dof.use_dof = true;
camData.dof.focus_distance = 6.35;
camData.dof.aperture_fstop = 5.6;
const cam = D.objects.new('HeroCam', camData);
scene.collection.objects.link(cam);
cam.location = [0.0, 0.0, 6.35];
cam.rotation_euler = [0.0, 0.0, 0.0];
scene.camera = cam;

await ba.session.save({ path: '/Users/sander/Developer/sigil/build/marketing/sigil-emblem.blend' });

// 1. Render transparent 1600x1600 Cycles GPU emblem (for Bloodshot hero/card/promo + app icon).
const render = await ba.render.frame({
  path: '/Users/sander/Developer/sigil/build/marketing/sigil-emblem-3d.png',
  device: 'GPU',
});

// 2. Render 3/4 angled Cycles GPU emblem variant (for promo motion / alternate hero).
root.rotation_euler = [0.34, -0.32, 0.10];
cam.location = [0.0, 0.0, 6.2];
const angled = await ba.render.frame({
  path: '/Users/sander/Developer/sigil/build/marketing/sigil-emblem-angled.png',
  device: 'GPU',
});

return {
  device: render.device,
  hero_luma: render.stats?.mean_luma,
  angled_luma: angled.stats?.mean_luma,
  warnings: [...(render.warnings || []), ...(angled.warnings || [])],
};
