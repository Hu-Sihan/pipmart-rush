import * as T from 'three'
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js'
import { gunzipSync } from 'fflate'

const colors = [0xed5442,0x37a4fc,0xffb32b,0x985ce4]
const productNames = ['Strawberry','Loaf','Milk','肉盒 • 切片','Chips','包装 • paper ff9bb0','Green','Pear','Apple','Orange','鲜冻 • 0 68b9ca','鲜冻 • 1 aa90e0','MintChip','Sundae','Cola','Cookies','Donut','Baguette','Croissant','菜心 • 青菜','冰鲜鲈鱼','包装 • soap 7bdbb5','包装 • jug 41c6e3','包装 • basin acd94e','包装 • tin 15948a','包装 • bottle ffdc54']

async function unpack(bytes){
  const file = gunzipSync(bytes)
  const size = new DataView(file.buffer,file.byteOffset).getUint32(0,true)
  const info = JSON.parse(new TextDecoder().decode(file.subarray(4,4+size)))
  const start = file.byteOffset + 4 + ((size+3) & ~3)
  function range([offset,length]){ return file.buffer.slice(start+offset,start+offset+length) }
  const textureURL = URL.createObjectURL(new Blob([range(info.palette)],{type:'image/png'}))
  const loader = new GLTFLoader(new T.LoadingManager().setURLModifier(() => textureURL))
  try {
    info.people = await Promise.all(info.people.map(span=>loader.parseAsync(range(span),'')))
  } finally { URL.revokeObjectURL(textureURL) }
  for(const m of info.meshes){
    const geometry = new T.BufferGeometry()
    const pos = new Int16Array(file.buffer,start+m.position,m.n)
    const indices = new Uint16Array(file.buffer,start+m.index,m.count)
    for(let i=1;i<m.count;i++) indices[i]+=indices[i-1]
    geometry.setIndex(new T.BufferAttribute(indices,1))
    geometry.setAttribute('position',new T.BufferAttribute(Float32Array.from(pos,x=>x*.001),3))
    geometry.setAttribute('normal',new T.BufferAttribute(new Int8Array(file.buffer,start+m.normal,m.n),3,true))
    geometry.setAttribute('color',new T.BufferAttribute(new Uint8Array(file.buffer,start+m.color,m.n),3,true))
    geometry.computeBoundingBox()
    m.geometry=geometry
  }
  return info
}

function softShadow(){
  const canvas=document.createElement('canvas')
  canvas.width=canvas.height=64
  const ctx=canvas.getContext('2d')
  const gradient=ctx.createRadialGradient(32,32,0,32,32,32)
  gradient.addColorStop(0,'#18343eee')
  gradient.addColorStop(.53,'#18343e80')
  gradient.addColorStop(1,'#18343e00')
  ctx.fillStyle=gradient;ctx.fillRect(0,0,64,64)
  return new T.MeshBasicMaterial({map:new T.CanvasTexture(canvas),transparent:true,depthWrite:false,opacity:.54})
}

function batch(scene,geometry,material,matrices){
  if(!matrices.length) return
  let obj
  if(matrices.length===1){
    obj=new T.Mesh(geometry,material)
    obj.matrix.copy(matrices[0])
    obj.matrixAutoUpdate=false
  }else{
    obj=new T.InstancedMesh(geometry,material,matrices.length)
    matrices.forEach((m,i)=>obj.setMatrixAt(i,m))
  }
  scene.add(obj)
  return obj
}

function figure(gltf,i){
  const root=gltf.scene
  root.scale.setScalar([2.54,2.65,2.37,2.56][i])
  root.traverse(o=>{
    if(o.isMesh){
      o.material=new T.MeshLambertMaterial({map:o.material.map,side:T.DoubleSide})
      o.frustumCulled=false
    }
  })
  const mixer=new T.AnimationMixer(root)
  const clip=name=>mixer.clipAction(T.AnimationClip.findByName(gltf.animations,name)).play()
  const idle=clip('idle'),walk=clip('walk')
  const left=root.getObjectByName('arm-left'), right=root.getObjectByName('arm-right')
  const gripL=new T.Quaternion().setFromEuler(new T.Euler(-.53,-Math.PI/2,0))
  const gripR=new T.Quaternion().setFromEuler(new T.Euler(-.53,Math.PI/2,0))
  let angle=Math.PI
  function move(p,hasCart,dt){
    const x=p.x-root.position.x,z=p.z-root.position.z
    const speed=Math.hypot(x,z)/Math.max(.001,dt)
    const moving=Math.min(1,speed*1.1)
    walk.setEffectiveWeight(moving).setEffectiveTimeScale(Math.min(2.4,speed*.44))
    idle.setEffectiveWeight(1-moving)
    mixer.update(dt)
    if(hasCart){
      angle=Math.atan2(p.cx-p.x,p.cz-p.z)
      left.quaternion.copy(gripL)
      right.quaternion.copy(gripR)
    }else if(p.phase==='wait') angle=0
    else if(speed>.1) angle=Math.atan2(x,z)
    root.rotation.y=angle
    root.position.set(p.x,0,p.z)
  }
  return {root,move}
}

export async function createWorld(canvas,asset){
  const renderer=new T.WebGLRenderer({canvas,antialias:true,alpha:false,powerPreference:'high-performance'})
  const info=await unpack(await asset('world.bin'))
  const scene=new T.Scene()
  const map=new T.Group()
  scene.add(map)
  const gl=renderer.getContext()
  const debug=gl.getExtension('WEBGL_debug_renderer_info')
  const software=debug && /swiftshader|llvmpipe|software|basic render/i.test(gl.getParameter(debug.UNMASKED_RENDERER_WEBGL))
  scene.background=new T.Color(0x81c4bf)
  const cam=new T.OrthographicCamera(-10,10,8,-8,1,112)
  const paint=new T.MeshLambertMaterial({vertexColors:true,side:T.DoubleSide})
  scene.add(new T.HemisphereLight(0xf6faff,0xffdfc3,1.82))
  const sun=new T.DirectionalLight(0xfff2dd,1.64)
  sun.position.set(-10,18,10)
  scene.add(sun)
  const fill=new T.DirectionalLight(0xe6f6ff,.45)
  fill.position.set(12,8,5)
  scene.add(fill)
  const plane=new T.PlaneGeometry(1,1).rotateX(-Math.PI/2)
  const shade=softShadow()
  const geo=new Map()
  const signs=[]
  for(const {geometry,name,instances} of info.meshes){
    geo.set(name,geometry)
    // Separate long rows into cells so a phone need not process every stocked shelf.
    const cells=new Map()
    for(const values of instances){
      const key=instances.length<5 ? 0 : Math.floor(values[12]/8)*100+Math.floor(values[14]/8)
      if(!cells.has(key)) cells.set(key,[])
      cells.get(key).push(new T.Matrix4().fromArray(values))
    }
    for(const cell of cells.values()){
      const sign=/泡泡门|泡泡灯|巧克力曲奇招牌|冰角|橘子吉祥物/.test(name)
      const mesh=batch(map,geometry,sign?paint.clone():paint,cell)
      if(sign){
        mesh.material.transparent=true
        signs.push({mesh,box:new T.Box3().setFromObject(mesh)})
      }
    }
  }
  batch(map,plane,shade,info.shadows.map(([x,z,w,d,r])=>
    new T.Matrix4().makeRotationY(r).scale(new T.Vector3(1.25*w+.96,1,1.25*d+.96)).setPosition(x+.15,.032,z-.08)))
  const under=new T.Mesh(plane,shade)
  under.position.set(.8,-1,1.2);under.scale.set(80,1,63);map.add(under)
  // Software WebGL: project the stationary map once. Moving shoppers remain 3D.
  let backdrop
  function cacheFloor(){
    const camera=new T.OrthographicCamera(-32,32,26,-26,1,112)
    camera.position.set(0,49,33)
    camera.lookAt(0,1,0)
    const target=new T.WebGLRenderTarget(2304,1872)
    const still=new T.Scene()
    still.background=scene.background
    for (const light of scene.children.filter(o=>o.isLight)) still.add(light.clone())
    still.add(map)
    renderer.setRenderTarget(target)
    renderer.render(still,camera)
    renderer.setRenderTarget(null)
    scene.add(map)
    backdrop=new T.Mesh(new T.PlaneGeometry(64,52),new T.MeshBasicMaterial({map:target.texture,depthWrite:false}))
    backdrop.position.y=1
    backdrop.quaternion.copy(camera.quaternion)
    backdrop.renderOrder=-100
    scene.add(backdrop)
  }
  const cart=()=>{const obj=new T.Mesh(geo.get('Cart'),paint);obj.scale.setScalar(1.55);scene.add(obj);return obj}
  const stacks=Array.from({length:3},()=>[cart(),cart()])
  const products=productNames.map(n=>{
    const g=geo.get(n)
    const size=g.boundingBox.getSize(new T.Vector3())
    const scale=.265/Math.max(size.x,size.z)
    return {g,scale}
  })
  const flat=c=>new T.MeshBasicMaterial({color:c})
  const pointer=new T.Group()
  for(const [r,h,c] of [[.31,.42,0x103d42],[.22,.30,0xffda31]]){
    const tip=new T.Mesh(new T.ConeGeometry(r,h,3),flat(c))
    tip.rotation.z=Math.PI
    tip.position.z=r===.22?.14:0
    pointer.add(tip)
  }
  pointer.rotation.x=-.95
  scene.add(pointer)
  const actors=info.people.map((source,i)=>{
    const person=figure(source,i)
    const ring=new T.Mesh(new T.RingGeometry(.49,.598,32).rotateX(-Math.PI/2),flat(colors[i]))
    const shadow=new T.Mesh(plane,shade)
    shadow.scale.set(1.8,1,1.8)
    const trolley=cart()
    const cast=new T.Mesh(plane,shade)
    cast.scale.set(2.13,1,1.49)
    const parcels=[]
    scene.add(person.root,ring,shadow,cast)
    const trail=new T.Group()
    for(const side of [-1,1]){
      const speedLine=new T.Mesh(new T.ConeGeometry(.058,1.55,5),flat(0xffdf51))
      speedLine.rotation.x=Math.PI*.5
      speedLine.position.set(.42*side,.46,.84)
      trail.add(speedLine)
    }
    scene.add(trail)
    return {person,ring,trolley,parcels,shadow,cast,trail}
  })
  // Short local-only effects read the event log without altering match state.
  const spark=new T.InstancedMesh(new T.OctahedronGeometry(.13),flat(0xffe363),84)
  spark.frustumCulled=false
  const glint=new T.Matrix4(), burst=new T.Vector3()
  scene.add(spark)
  let width=0,height=0,fx=0,fz=0,first=true,hero=0
  const projection=new T.Vector3()
  function draw(g,me,dt){
    const w=canvas.clientWidth||innerWidth,h=canvas.clientHeight||innerHeight
    if(software&&g.intro&&hero===1&&w===width&&h===height)return
    if(software&&!g.intro&&!backdrop)cacheFloor()
    if(backdrop){backdrop.visible=!g.intro;map.visible=!!g.intro}
    if(w!==width||h!==height){
      width=w;height=h
      renderer.setPixelRatio(Math.min(devicePixelRatio,software?1:1.75,1650/Math.max(w,h)))
      renderer.setSize(w,h,false)
    }
    const entering=me.phase==='wait'
    const cx=me.x+(entering?-1:0),cz=me.z-(entering?3.15:.32)
    const snap=first||Math.hypot(cx-fx,cz-fz)>13
    const alpha=snap?1:1-Math.exp(-10*dt)
    fx+=(cx-fx)*alpha;fz+=(cz-fz)*alpha
    const intro=g.intro?1:0
    const t=performance.now()*.001
    hero=first||software?intro:hero+(intro-hero)*Math.min(1,dt*8)
    first=false
    const aspect=w/h,wide=aspect>1.12
    const full=wide?Math.max(44,88/aspect):Math.max(43,61/aspect)
    const view=T.MathUtils.lerp(Math.max(16,13/aspect),full,hero)
    cam.right=view*aspect/2;cam.left=-cam.right;cam.top=view/2;cam.bottom=-cam.top
    cam.updateProjectionMatrix()
    const distance=33+10*hero
    const yaw=(.29+.055*Math.sin(t*.36))*hero
    const shift=wide?.163*view*aspect*hero:0
    const x=fx*(1-hero)-Math.cos(yaw)*shift
    const z=fz*(1-hero)+Math.sin(yaw)*shift
    cam.position.set(x+Math.sin(yaw)*distance,49,z+Math.cos(yaw)*distance)
    cam.lookAt(x,1+hero*.55,z)
    cam.updateMatrixWorld()
    pointer.visible=!intro
    for(const {mesh,box} of signs){
      const obscured=!intro&&me.x>box.min.x-.55&&me.x<box.max.x+.55&&me.z<=box.max.z&&me.z>box.min.z-box.max.y*.76
      mesh.material.opacity=obscured?.19:1
      mesh.material.depthWrite=!obscured
    }
    for(let i=0;i<3;i++){
      const e=g.events.find(e=>e.kind==='take'&&e.val===i)
      const progress=e?T.MathUtils.clamp((g.t-e.t)*2.6,0,1):1
      for(let j=0;j<2;j++){
        const slot=stacks[i][j]
        slot.position.set(-18.523+i*1.377,0,12.42-2.09*(j+1-progress))
        slot.rotation.y=Math.PI*.5
        slot.scale.setScalar(1.55*(j?Math.max(.01,progress):1))
      }
    }
    for(const p of g.p){
      const {person,ring,trolley,parcels,shadow,cast,trail}=actors[p.i]
      const attached=p.phase==='shop'||p.phase==='scan'
      trail.visible=attached&&p.dash>0
      if(trail.visible){
        trail.position.set(p.x,0,p.z)
        trail.rotation.y=Math.atan2(p.x-p.cx,p.z-p.cz)
        trail.scale.z=Math.min(1,p.dash*15)
      }
      person.move(p,attached,dt)
      ring.position.set(p.x,.101,p.z)
      shadow.position.set(p.x+.06,.096,p.z-.02)
      if(p.i===me.i) pointer.position.set(p.x,2.66+.1*Math.sin(g.t*6),p.z)
      cast.visible=trolley.visible=attached
      if(!attached) continue
      trolley.position.set(p.cx,0,p.cz)
      trolley.rotation.y=Math.atan2(p.z-p.cz,p.cx-p.x)
      cast.position.set(p.cx,.092,p.cz)
      cast.rotation.y=trolley.rotation.y
      for(let j=0;j<Math.max(p.bag.length,parcels.length);j++){
        if(j>=p.bag.length){parcels[j].visible=false;continue}
        const product=products[p.bag[j]]
        if(!parcels[j]){
          const obj=new T.Mesh(product.g,paint)
          trolley.add(obj)
          parcels.push(obj)
        }
        const parcel=parcels[j]
        parcel.visible=true
        parcel.geometry=product.g
        parcel.scale.setScalar(product.scale/1.55)
        parcel.position.set(.052+(j%3-1)*.20,.516+Math.floor(j/6)*.14,(Math.floor(j/3)%2-.5)*.185)
      }
    }
    spark.count=0
    for(const e of g.events){
      const f=(g.t-e.t)/.47
      if(f<0||f>=1||e.kind==='take'||e.kind==='return') continue
      const r=(e.kind==='pick'?.74:1.65)*Math.sqrt(f)
      for(let j=0;j<7&&spark.count<84;j++){
        const theta=j*2*Math.PI/7
        burst.set(e.x+r*Math.cos(theta),1.15+Math.sin(f*Math.PI)*.85,e.z+r*Math.sin(theta))
        glint.makeScale(1-f,1.6*(1-f),1-f).setPosition(burst)
        spark.setMatrixAt(spark.count++,glint)
      }
    }
    spark.instanceMatrix.needsUpdate=!!spark.count
    renderer.render(scene,cam)
  }
  draw.project=(x,z,y=1)=>{
    projection.set(x,y,z).project(cam)
    return {x:(projection.x+1)*width/2,y:(1-projection.y)*height/2}
  }
  return draw
}

