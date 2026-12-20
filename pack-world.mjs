/** Optional art pipeline: from the PipMart Blender export and Kenney Mini Characters.
 *  The generated assets/world.bin ships with the game; normal builds need no GLBs.
 */
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs'
import { gzipSync } from 'node:zlib'
import assert from 'node:assert/strict'
import { Matrix4, Quaternion, Vector3 } from 'three'

const read = path => readFileSync(new URL(path, import.meta.url))
const src = read('../godot/pipmart.glb')
const jsonEnd = 20 + src.readUInt32LE(12)
const gltf = JSON.parse(src.subarray(20, jsonEnd))
function attr(index, Type, width) {
  const a = gltf.accessors[index], view = gltf.bufferViews[a.bufferView]
  assert(!view.byteStride && !a.sparse)
  const offset = src.byteOffset + jsonEnd + 8 + (view.byteOffset ?? 0) + (a.byteOffset ?? 0)
  return new Type(src.buffer, offset, a.count * width)
}

// Pack the channels separately. The entire supermarket fits inside ±32.767 m.
const blocks = []
let length = 0
function put(array) {
  const start = length, pad = (-array.byteLength) & 3
  blocks.push(Buffer.from(array.buffer, array.byteOffset, array.byteLength), Buffer.alloc(pad))
  length += array.byteLength + pad
  return start
}
const meshes = gltf.meshes.map(({name, primitives: [p]}) => {
  const pos = attr(p.attributes.POSITION, Float32Array, 3)
  const norms = attr(p.attributes.NORMAL, Float32Array, 3)
  const rgba = attr(p.attributes.COLOR_0, Uint16Array, 4)
  const idx = attr(p.indices, Uint16Array, 1)
  assert(gltf.accessors[p.indices].componentType === 5123 && pos.every(v => Math.abs(v) < 32.767))
  const position = put(Int16Array.from(pos, x => Math.round(x * 1000)))
  const normal = put(Int8Array.from(norms, x => Math.round(127 * x)))
  const rgb = new Uint8Array(pos.length)
  for (let a=0, b=0; a<rgb.length; a+=3, b+=4) {
    for (let c=0;c<3;c++) rgb[a+c] = Math.round(rgba[b+c] / 257)
  }
  return { name, n:pos.length, position, normal, color:put(rgb), index:put(Uint16Array.from(idx, (x,i)=>x-(idx[i-1] || 0))), count:idx.length, instances:[] }
})
const shadows = []
function visit(i, parent) {
  const node = gltf.nodes[i]
  assert(!node.matrix)
  const at = new Vector3(...(node.translation || []))
  if (node.name === 'Plant_025') at.x = -2.1
  if (node.name === 'Plant_022') at.x = -19.47
  if (node.name === 'Plant_023') at.set(-19.46, 0, 13.92)
  if (node.name.startsWith('Hit')) {
    const pos = at.applyMatrix4(parent)
    if (!node.name.includes('Box') || node.scale[2] > .45) {
      const yaw = Math.atan2(parent.elements[8], parent.elements[0])
      shadows.push([pos.x, pos.z, node.scale[0], node.scale[2], yaw].map(x => +x.toFixed(3)))
    }
    return
  }
  if (/^入口取车_/.test(node.name)) return
  const transform = new Matrix4().compose(at, new Quaternion(...(node.rotation || [])), new Vector3(...(node.scale || [1,1,1]))).premultiply(parent)
  if (node.mesh !== undefined) meshes[node.mesh].instances.push(transform.elements.map(x => +x.toFixed(5)))
  for (const child of node.children || []) visit(child, transform)
}
for (const root of gltf.scenes[gltf.scene].nodes) visit(root, new Matrix4())
assert(meshes.find(m=>m.name==='Cart') && meshes.reduce((n,m)=>n+m.instances.length,0) > 2400)
const people = ['female-b','male-a','female-c','male-d'].map((which,i) => {
  const base = i===3 ? '../kenney_mini-characters/Models/GLB format/' : '../godot/characters/'
  const glb = read(base + 'character-' + which + '.glb')
  return [put(glb),glb.length]
})
const palette = read('../godot/characters/Textures/colormap.png')
const header = Buffer.from(JSON.stringify({meshes,shadows,people,palette:[put(palette),palette.length]}))
const size = Buffer.alloc(4)
size.writeUInt32LE(header.length)
const data = gzipSync(Buffer.concat([size,header,Buffer.alloc(-header.length & 3),...blocks]), {level:9})
mkdirSync(new URL('assets/', import.meta.url), {recursive:true})
writeFileSync(new URL('assets/world.bin', import.meta.url), data)
console.log('Packed', meshes.length, 'meshes +', people.length, 'shoppers in', data.length, 'bytes')


