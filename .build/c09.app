/* ================= APP STATE ================= */
let renderer,scene,camera,controls,composer,bloomPass,solidMat,glowMat;
let sun,moonLight,hemi,skyMesh,sunDisc,moonDisc,starField,cloudMesh;
const CLOUD_DAY=new THREE.Color(0x4a3a5e),CLOUD_NIGHT=new THREE.Color(0x16101f);
let pointLights=[];
let cloudState=[];
const windowGlow={value:0};
// shared neon power uniforms: uNeonGlow = night factor (0 day .. 1 night),
// uNeonTime drives the rising chase; referenced by glowMat's onBeforeCompile
const neonGlow={value:0},neonTime={value:0};
let timeOfDay=0.82,timeSpeed=1,lastActive=0,tween=null; // the city boots at night
const DAY_LEN=180;
let fpsFrames=0,fpsTime=0,fpsVal=0,frameNo=0;
let scrubbing=false;
const settings={bloom:0.9,exposure:1.0,fog:1.0,pixel:1.0,shadows:true,autoRot:true,quality:'medium',
  citizens:true,traffic:true,rain:true,sky:true,smog:true,stars:true};
const $=id=>document.getElementById(id);
const overlayEl={bar:null,txt:null};
function setOverlay(p,text){
  if(overlayEl.bar)overlayEl.bar.style.width=(p*100).toFixed(0)+'%';
  if(overlayEl.txt&&text)overlayEl.txt.textContent=text;
}

/* ================= SKY & LIGHTS ================= */
// chem-smog sky: violet zenith, magenta horizon glow, toxic sunset
const C={topNight:new THREE.Color(0x07030f),topDay:new THREE.Color(0x4a3a7e),topDusk:new THREE.Color(0x3d1a5e),
  horNight:new THREE.Color(0x2a0f3d),horDay:new THREE.Color(0x9a7ab8),horDusk:new THREE.Color(0xff4fa8),
  sunLow:new THREE.Color(0xff6a2a),sunHigh:new THREE.Color(0xffd9a0)};
const curTop=new THREE.Color(),curHor=new THREE.Color(),curSun=new THREE.Color();
const sunDirV=new THREE.Vector3(),tmpCol=new THREE.Color();
let dayF=1,nightF=0,duskF=0;

function buildSkyAndLights(){
  // gradient dome
  const skyGeo=new THREE.SphereGeometry(2600,32,20);
  const skyMat=new THREE.ShaderMaterial({
    side:THREE.BackSide,depthWrite:false,fog:false,
    uniforms:{topColor:{value:new THREE.Color()},horizonColor:{value:new THREE.Color()},
      sunDir:{value:new THREE.Vector3(0,1,0)},sunColor:{value:new THREE.Color(0xffa04d)},sunIntensity:{value:1}},
    vertexShader:`varying vec3 vDir; void main(){ vDir=position; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.0); }`,
    fragmentShader:`
      uniform vec3 topColor,horizonColor,sunColor; uniform vec3 sunDir; uniform float sunIntensity;
      varying vec3 vDir;
      void main(){
        vec3 d=normalize(vDir);
        float t=pow(clamp(d.y,0.0,1.0),0.55);
        vec3 col=mix(horizonColor,topColor,t);
        col=mix(col,horizonColor*0.55,clamp(-d.y*4.0,0.0,1.0));
        float s=max(dot(d,normalize(sunDir)),0.0);
        col+=sunColor*(pow(s,240.0)*1.7+pow(s,14.0)*0.3*sunIntensity+pow(s,3.0)*0.09*sunIntensity);
        gl_FragColor=vec4(col,1.0);
      }`
  });
  skyMesh=new THREE.Mesh(skyGeo,skyMat);
  skyMesh.renderOrder=-1000;skyMesh.frustumCulled=false;
  scene.add(skyMesh);
  // sun & moon discs (the sun reads as a dim chem-star through the smog)
  sunDisc=new THREE.Mesh(new THREE.CircleGeometry(70,28),new THREE.MeshBasicMaterial({color:0xffedb8,fog:false}));
  moonDisc=new THREE.Mesh(new THREE.CircleGeometry(44,28),new THREE.MeshBasicMaterial({color:0xe8eeff,fog:false}));
  sunDisc.frustumCulled=false;moonDisc.frustumCulled=false;
  scene.add(sunDisc,moonDisc);
  // stars
  const starG=boxGeometry([{x:0,y:0,z:0,sx:1,sy:1,sz:1,r:1,g:1,b:1}]);
  starField=new THREE.InstancedMesh(starG,new THREE.MeshBasicMaterial({color:0xdfe8ff,transparent:true,opacity:0,fog:false,depthWrite:false}),800);
  starField.frustumCulled=false;
  const sr=lcg(SEED^0x57A45);
  for(let i=0;i<800;i++){
    const a=sr()*TAU,e=Math.asin(sr()*0.98+0.02),R=2350;
    dummy.position.set(Math.cos(a)*Math.cos(e)*R,Math.sin(e)*R,Math.sin(a)*Math.cos(e)*R);
    // big enough to read as points at 2350 voxels away
    dummy.rotation.set(0,0,0);dummy.scale.setScalar(3+sr()*6);dummy.updateMatrix();
    starField.setMatrixAt(i,dummy.matrix);
  }
  scene.add(starField);
  // smog layer: low violet decks drifting over the city
  const cloudG=boxGeometry([{x:0,y:0,z:0,sx:1,sy:1,sz:1,r:1,g:1,b:1}]);
  cloudMesh=new THREE.InstancedMesh(cloudG,new THREE.MeshBasicMaterial({color:0x4a3a5e,transparent:true,opacity:0.62}),40);
  cloudMesh.frustumCulled=false;
  const cr2=lcg(SEED^0xC10D);
  cloudState=[];
  for(let i=0;i<40;i++){
    cloudState.push({x:(cr2()-0.5)*1800,y:120+cr2()*70,z:(cr2()-0.5)*1800,
      sx:26+cr2()*46,sy:6+cr2()*7,sz:14+cr2()*22,spd:2.5+cr2()*3});
  }
  scene.add(cloudMesh);
  // sun, moon, hemisphere (ambient is violet concrete, not grass)
  sun=new THREE.DirectionalLight(0xfff3e0,2.6);
  sun.castShadow=true;
  sun.shadow.mapSize.set(4096,4096);
  sun.shadow.camera.left=-260;sun.shadow.camera.right=260;
  sun.shadow.camera.top=260;sun.shadow.camera.bottom=-260;
  sun.shadow.camera.near=50;sun.shadow.camera.far=1400;
  sun.shadow.bias=-0.0004;sun.shadow.normalBias=1.5;
  scene.add(sun,sun.target);
  moonLight=new THREE.DirectionalLight(0x9db4ff,0);
  scene.add(moonLight);
  hemi=new THREE.HemisphereLight(0x6a5a8e,0x1a1626,0.9);
  scene.add(hemi);
  // 24 landmark point lights for night: alternating cyan / magenta
  const spots=[
    [20,16,40],[-20,16,40],[20,16,0],[-20,16,0],           // grand spire plaza
    [0,18,-94],[9,16,-97],[-9,16,-97],                      // palace gate
    [125,32,10],[112,28,2],[138,28,2],[112,28,20],[138,28,20], // shrine hill
    [-130,44,30],[-116,38,16],[-144,38,16],[-130,38,46],    // corpo tower
    [-25,12,224],[-5,12,224],[15,12,224],[55,12,224],[75,12,224],[-42,26,228], // dockyard
    [0,16,120],[0,16,60]                                    // Suzaku avenue
  ];
  for(let i=0;i<spots.length;i++){
    const [x,y,z]=spots[i];
    const pl=new THREE.PointLight(i%2?0xff5ad0:0x66e0ff,0,85,2);
    pl.position.set(x,y,z);
    scene.add(pl);
    pointLights.push(pl);
  }
}
function updateDayNight(time){
  const ang=(timeOfDay-0.25)*TAU;
  sunDirV.set(Math.cos(ang)*0.78,Math.sin(ang),Math.cos(ang)*0.42).normalize();
  dayF=smoothstep(-0.06,0.20,sunDirV.y);
  nightF=1-dayF;
  duskF=Math.pow(clamp01(1-Math.abs(sunDirV.y)/0.30),1.4);
  // sky colours
  curTop.copy(C.topNight).lerp(C.topDay,dayF).lerp(C.topDusk,duskF*0.35);
  curHor.copy(C.horNight).lerp(C.horDay,dayF).lerp(C.horDusk,duskF*0.85);
  const su=skyMesh.material.uniforms;
  su.topColor.value.copy(curTop);
  su.horizonColor.value.copy(curHor);
  su.sunDir.value.copy(sunDirV);
  curSun.copy(C.sunLow).lerp(C.sunHigh,clamp01(sunDirV.y/0.5));
  su.sunColor.value.copy(curSun);
  su.sunIntensity.value=0.4+dayF;
  // water reflection probe follows the sun
  waterUni.uSunDir.value.copy(sunDirV);
  waterUni.uSunCol.value.copy(curSun).multiplyScalar(0.3+dayF);
  skyMesh.position.copy(camera.position);
  // sun & moon discs
  sunDisc.position.copy(camera.position).addScaledVector(sunDirV,2300);
  moonDisc.position.copy(camera.position).addScaledVector(sunDirV,-2300);
  sunDisc.lookAt(camera.position);
  moonDisc.lookAt(camera.position);
  sunDisc.visible=sunDirV.y>-0.12;
  moonDisc.visible=sunDirV.y<0.12;
  // lights
  sun.color.copy(curSun);
  sun.intensity=dayF*2.6;
  sun.visible=dayF>0.01;
  moonLight.intensity=nightF*0.5;
  moonLight.position.copy(sunDirV).multiplyScalar(-500).add(controls.target);
  hemi.intensity=0.25+dayF*0.75;
  hemi.color.copy(curHor);
  // shadows follow the camera target, snapped to 8-voxel steps
  const tx=Math.round(controls.target.x/8)*8,ty=Math.round(controls.target.y/8)*8,tz=Math.round(controls.target.z/8)*8;
  sun.target.position.set(tx,ty,tz);
  sun.position.set(tx,ty,tz).addScaledVector(sunDirV,500);
  // fog: the smog is thick and never fully clears
  scene.fog.color.copy(curHor);
  scene.fog.density=(0.0013+nightF*0.0011)*settings.fog;
  // night window glow + lantern point lights
  windowGlow.value=nightF;
  neonGlow.value=nightF;
  neonTime.value=time;
  const flick=0.86+0.14*Math.sin(time*11.3)*Math.sin(time*7.1+1.7);
  for(let i=0;i<pointLights.length;i++){
    pointLights[i].intensity=nightF*95*flick*(0.9+0.1*Math.sin(time*13+i*2.3));
  }
  // stars & smog
  starField.material.opacity=nightF*0.9;
  starField.visible=settings.stars&&nightF>0.05;
  // smog decks fade to near-black at night instead of staying bright
  cloudMesh.material.color.copy(CLOUD_DAY).lerp(CLOUD_NIGHT,nightF);
  starField.rotation.y=time*0.005;
  starField.position.copy(camera.position);
}
function updateClouds(dt){
  if(!cloudMesh.visible)return;
  for(let i=0;i<cloudState.length;i++){
    const c=cloudState[i];
    c.x+=c.spd*dt;
    if(c.x>900)c.x=-900;
    dummy.position.set(c.x,c.y,c.z);
    dummy.rotation.set(0,0,0);
    dummy.scale.set(c.sx,c.sy,c.sz);
    dummy.updateMatrix();
    cloudMesh.setMatrixAt(i,dummy.matrix);
  }
  cloudMesh.instanceMatrix.needsUpdate=true;
}

/* ================= POST ================= */
function buildPost(){
  composer=new EffectComposer(renderer);
  composer.addPass(new RenderPass(scene,camera));
  bloomPass=new UnrealBloomPass(new THREE.Vector2(window.innerWidth,window.innerHeight),settings.bloom,0.6,0.72);
  composer.addPass(new OutputPass());
}

/* ================= CAMERA PRESETS ================= */
const PRESETS=[
  {n:'Skyline',p:[260,190,330],t:[0,30,0]},
  {n:'Grand Spire',p:[72,72,112],t:[0,55,20]},
  {n:'Corpo Palace',p:[85,60,-48],t:[0,20,-122]},
  {n:'Shrine Hill',p:[205,78,85],t:[125,28,10]},
  {n:'Arasaka Tower',p:[-52,78,98],t:[-130,42,30]},
  {n:'Dockyard',p:[30,58,335],t:[15,10,235]},
  {n:'Neon Gate Trail',p:null,t:null},
  {n:'Night Market',p:[240,150,300],t:[0,30,0],time:21.5/24}
];
function flyTo(i){
  const P=PRESETS[i];
  let p=P.p,t=P.t;
  if(i===6){ // neon gate trail, computed from the summit
    const [sx,sz]=summit;const g=groundAt(sx,sz);
    p=[sx+75,g+55,sz+85];t=[sx,g+10,sz];
  }
  if(P.time!==undefined)timeOfDay=P.time;
  tween={t:0,dur:1.2,
    p0:camera.position.clone(),p1:new THREE.Vector3(...p),
    t0:controls.target.clone(),t1:new THREE.Vector3(...t)};
  controls.enabled=false;
  lastActive=performance.now();
}
function updateTween(dt){
  if(!tween)return;
  tween.t+=dt;
  let k=clamp01(tween.t/tween.dur);
  k=k<0.5?4*k*k*k:1-Math.pow(-2*k+2,3)/2; // easeInOutCubic
  camera.position.lerpVectors(tween.p0,tween.p1,k);
  controls.target.lerpVectors(tween.t0,tween.t1,k);
  if(tween.t>=tween.dur){tween=null;controls.enabled=true;}
}

/* ================= UI PANEL ================= */
function buildPanel(){
  const body=$('panelBody');
  body.innerHTML=`
  <div class="row"><label>Time</label><input id="uiTime" type="range" min="0" max="24" step="0.05" value="${(timeOfDay*24).toFixed(2)}"><span class="val" id="uiTimeV"></span></div>
  <div class="row"><label>Speed</label><input id="uiSpeed" type="range" min="0" max="60" step="1" value="1"><span class="val" id="uiSpeedV">1×</span></div>
  <div class="row"><label>Bloom</label><input id="uiBloom" type="range" min="0" max="2" step="0.05" value="${settings.bloom}"><span class="val" id="uiBloomV"></span></div>
  <div class="row"><label>Exposure</label><input id="uiExp" type="range" min="0.4" max="1.8" step="0.05" value="${settings.exposure}"><span class="val" id="uiExpV"></span></div>
  <div class="row"><label>Smog / fog</label><input id="uiFog" type="range" min="0" max="2" step="0.05" value="${settings.fog}"><span class="val" id="uiFogV"></span></div>
  <div class="row"><label>Pixel ratio</label><select id="uiPixel">
    <option value="0.75">0.75</option><option value="1" selected>1</option><option value="1.25">1.25</option><option value="1.5">1.5</option>
  </select></div>
  <div class="row"><label>Quality</label><select id="uiQuality">
    <option value="low">Low</option><option value="medium" selected>Medium</option><option value="high">High</option>
  </select></div>
  <div class="toggles">
    <label><input id="uiShadows" type="checkbox" checked> Shadows</label>
    <label><input id="uiAutoRot" type="checkbox" checked> Auto-rotate</label>
    <label><input id="uiCitizens" type="checkbox" checked> Citizens</label>
    <label><input id="uiTraffic" type="checkbox" checked> Traffic</label>
    <label><input id="uiRain" type="checkbox" checked> Rain</label>
    <label><input id="uiSky" type="checkbox" checked> Lanterns</label>
    <label><input id="uiSmog" type="checkbox" checked> Smog</label>
    <label><input id="uiStars" type="checkbox" checked> Stars</label>
  </div>
  <div class="row"><button class="mini" id="uiNew">New city (N)</button><button class="mini" id="uiViews">Views 1-8</button></div>
  <div id="stats"><span id="fps">-- fps</span><br><span id="statsLine">…</span></div>`;
  const bind=(id,fn)=>{const el=$(id);el.addEventListener('input',()=>fn(el));};
  const tEl=$('uiTime');
  tEl.addEventListener('pointerdown',()=>{scrubbing=true;});
  window.addEventListener('pointerup',()=>{scrubbing=false;});
  bind('uiTime',el=>{timeOfDay=parseFloat(el.value)/24;});
  bind('uiSpeed',el=>{timeSpeed=parseFloat(el.value);$('uiSpeedV').textContent=timeSpeed+'×';});
  bind('uiBloom',el=>{settings.bloom=parseFloat(el.value);$('uiBloomV').textContent=settings.bloom.toFixed(2);});
  bind('uiExp',el=>{settings.exposure=parseFloat(el.value);renderer.toneMappingExposure=settings.exposure;$('uiExpV').textContent=settings.exposure.toFixed(2);});
  bind('uiFog',el=>{settings.fog=parseFloat(el.value);$('uiFogV').textContent=settings.fog.toFixed(2);});
  bind('uiPixel',el=>{settings.pixel=parseFloat(el.value);applyPixelRatio();});
  bind('uiQuality',el=>{applyQuality(el.value);});
  bind('uiShadows',el=>{settings.shadows=el.checked;renderer.shadowMap.enabled=el.checked;sun.castShadow=el.checked;scene.traverse(o=>{if(o.material)o.material.needsUpdate=true;});});
  bind('uiAutoRot',el=>{settings.autoRot=el.checked;});
  bind('uiCitizens',el=>{settings.citizens=el.checked;citizens.visible=el.checked;for(const m of citizens.userData.parts)m.visible=el.checked;});
  bind('uiTraffic',el=>{settings.traffic=el.checked;cars.visible=el.checked;drones.visible=el.checked;});
  bind('uiRain',el=>{settings.rain=el.checked;rain.visible=el.checked;});
  bind('uiSky',el=>{settings.sky=el.checked;});
  bind('uiSmog',el=>{settings.smog=el.checked;cloudMesh.visible=el.checked;});
  bind('uiStars',el=>{settings.stars=el.checked;});
  $('uiNew').addEventListener('click',newCity);
  $('uiViews').addEventListener('click',()=>flyTo(0));
  $('uiBloomV').textContent=settings.bloom.toFixed(2);
  $('uiExpV').textContent=settings.exposure.toFixed(2);
  $('uiFogV').textContent=settings.fog.toFixed(2);
  $('panelHead').addEventListener('click',()=>{
    const p=$('panel');p.classList.toggle('collapsed');
    $('panelArrow').textContent=p.classList.contains('collapsed')?'▸':'▾';
  });
}
function applyPixelRatio(){
  const pr=Math.min(window.devicePixelRatio||1,settings.pixel);
  renderer.setPixelRatio(pr);
  composer.setPixelRatio(pr);
  onResize();
}
function applyQuality(q){
  settings.quality=q;
  const size=q==='high'?4096:2048;
  sun.shadow.mapSize.set(size,size);
  if(sun.shadow.map){sun.shadow.map.dispose();sun.shadow.map=null;}
  citizens.count=q==='low'?150:MAXCIT;
  if(q==='low')settings.sky=false;
  else settings.sky=true;
  $('uiSky').checked=settings.sky;
  if(q==='low'&&rain){settings.rain=false;rain.visible=false;$('uiRain').checked=false;}
  refrEvery=q==='low'?12:6;
}
function newCity(){
  const s=(Math.random()*0x7fffffff)|0;
  location.search='?seed='+s;
  location.reload();
}

/* ================= INPUT ================= */
function bindKeys(){
  window.addEventListener('keydown',e=>{
    lastActive=performance.now();
    if(e.target&&(e.target.tagName==='INPUT'||e.target.tagName==='SELECT'))return;
    const k=e.key;
    if(k>='1'&&k<='8'){flyTo(parseInt(k,10)-1);}
    else if(k==='t'||k==='T'){timeSpeed=timeSpeed===1?20:1;$('uiSpeed').value=timeSpeed;$('uiSpeedV').textContent=timeSpeed+'×';}
    else if(k==='n'||k==='N'){newCity();}
  });
  window.addEventListener('wheel',()=>{lastActive=performance.now();},{passive:true});
  window.addEventListener('pointerdown',()=>{lastActive=performance.now();});
}
function onResize(){
  camera.aspect=window.innerWidth/window.innerHeight;
  camera.updateProjectionMatrix();
  renderer.setSize(window.innerWidth,window.innerHeight);
  if(composer)composer.setSize(window.innerWidth,window.innerHeight);
}

/* ================= BEACON BEAM ================= */
// Rotating cyan beam at the dockyard beacon spire (lx=-42, lz=228 from genHarbour):
//  - additive volumetric cone = the visible light path through the smog
//  - THREE.SpotLight    = real projection light on terrain, piers and boats
//  - water shader term  = the cone projected onto the sea surface (uBeam*)
let beamGroup=null,beamPitch=null,beamCone=null,beamSpot=null,beamHalo=null;
const beamDirV=new THREE.Vector3(0,0,1);
function buildLighthouseBeam(){
  const lx=-42,lz=228;
  const gl=groundAt(lx,lz);           // beacon voxels sit at gl+15 (c05.landmarks)
  beamGroup=new THREE.Group();
  beamGroup.position.set(lx,gl+15.5,lz);
  scene.add(beamGroup);
  beamPitch=new THREE.Group();        // fixed downward tilt so the beam reaches the water
  beamPitch.rotation.x=0.10;
  beamGroup.add(beamPitch);
  const LEN=300,R=Math.tan(0.14)*LEN; // ~8° full cone, 300 long
  const geo=new THREE.ConeGeometry(R,LEN,48,1,true);
  geo.translate(0,-LEN/2,0);          // apex to the origin ...
  geo.rotateX(-Math.PI/2);            // ... and axis along +Z
  const mat=new THREE.ShaderMaterial({
    transparent:true,depthWrite:false,blending:THREE.AdditiveBlending,side:THREE.DoubleSide,
    uniforms:{uCol:{value:new THREE.Color(0x7ae8ff)},uI:{value:0}},
    vertexShader:`
      varying vec3 vN; varying vec3 vW; varying float vL;
      void main(){
        vL=clamp(position.z/${LEN.toFixed(1)},0.0,1.0);
        vN=normalize(mat3(modelMatrix)*normal);
        vec4 wp=modelMatrix*vec4(position,1.0);
        vW=wp.xyz;
        gl_Position=projectionMatrix*viewMatrix*wp;
      }`,
    fragmentShader:`
      uniform vec3 uCol; uniform float uI;
      varying vec3 vN; varying vec3 vW; varying float vL;
      void main(){
        vec3 v=normalize(cameraPosition-vW);
        float rim=pow(1.0-abs(dot(normalize(vN),v)),1.4); // silhouette edges glow
        float a=uI*pow(1.0-vL,1.7)*(0.30+0.70*rim);
        gl_FragColor=vec4(uCol*a,a);
      }`
  });
  beamCone=new THREE.Mesh(geo,mat);
  beamCone.renderOrder=3;
  beamCone.frustumCulled=false;
  beamPitch.add(beamCone);
  // real projection light (no shadows: the directional map already covers the city)
  beamSpot=new THREE.SpotLight(0x8ae8ff,0,520,0.16,0.5,1.5);
  beamSpot.position.set(0,0,1);
  beamSpot.target.position.set(0,0,200);
  beamPitch.add(beamSpot);
  beamPitch.add(beamSpot.target);
  // lamp halo
  beamHalo=new THREE.Mesh(
    new THREE.SphereGeometry(2.6,16,12),
    new THREE.MeshBasicMaterial({color:0xd0f4ff,transparent:true,opacity:0,
      blending:THREE.AdditiveBlending,depthWrite:false}));
  beamHalo.renderOrder=3;
  beamGroup.add(beamHalo);
}
function updateBeam(time){
  if(!beamGroup)return;
  beamGroup.rotation.y=time*0.55;     // one full sweep every ~11.4 s
  const mix=0.12+0.88*nightF;         // beam reads strongest at night
  beamCone.material.uniforms.uI.value=0.6*mix;
  beamSpot.intensity=2600*mix+150;
  beamHalo.material.opacity=0.55*mix;
  beamPitch.getWorldDirection(beamDirV);
  waterUni.uBeamPos.value.copy(beamGroup.position);
  waterUni.uBeamDir.value.copy(beamDirV);
  waterUni.uBeamI.value=0.38*mix;
}

/* ================= MAIN LOOP ================= */
let lastT=0;
function loop(now){
  requestAnimationFrame(loop);
  const time=now*0.001;
  let dt=lastT?time-lastT:0.016;
  lastT=time;
  if(dt>0.05)dt=0.05;
  frameNo++;
  // time of day
  timeOfDay+=dt*timeSpeed/DAY_LEN;
  if(timeOfDay>=1)timeOfDay-=1;
  // tween & controls
  updateTween(dt);
  if(!tween){
    controls.autoRotate=settings.autoRot&&(performance.now()-lastActive>25000);
    controls.autoRotateSpeed=0.25;
    controls.update();
    // keep the pan target inside the island
    const t=controls.target;
    t.x=Math.max(-290,Math.min(290,t.x));
    t.z=Math.max(-290,Math.min(290,t.z));
    t.y=Math.max(0,Math.min(120,t.y));
  }
  updateDayNight(time);
  updateBeam(time);
  updateClouds(dt);
  updateCreatures(dt,time,nightF,camera.position);
  updateHoloAds(time,nightF);
  // water: shared time uniform + periodic reflection-cube refresh
  waterUni.uTime.value=time;
  if(cubeCam&&(frameNo%refrEvery)===0){
    // probe rides with the viewer: a fixed centre probe mirrors the city at
    // the wrong parallax for water far from the middle of the map
    cubeCam.position.set(camera.position.x,Math.max(camera.position.y,10),camera.position.z);
    const sv=seaMesh.visible,iv=inlandWater.visible;
    seaMesh.visible=false;inlandWater.visible=false;
    cubeCam.update(renderer,scene);
    seaMesh.visible=sv;inlandWater.visible=iv;
  }
  // bloom breathes with the night
  bloomPass.strength=settings.bloom*(1+nightF*0.6);
  composer.render();
  // HUD
  fpsFrames++;
  if(time-fpsTime>0.5){fpsVal=Math.round(fpsFrames/(time-fpsTime));fpsFrames=0;fpsTime=time;
    const fpsEl=$('fps');if(fpsEl)fpsEl.textContent=fpsVal+' fps';
    const st=$('statsLine');
    if(st)st.textContent=meshedChunks+' chunks · '+Math.round(triCount/1000)+'k triangles · '+citizens.count+' citizens';
  }
  const hh=Math.floor(timeOfDay*24),mm=Math.floor((timeOfDay*24-hh)*60);
  const clkTxt=String(hh).padStart(2,'0')+':'+String(mm).padStart(2,'0');
  const clk=$('clock');
  if(clk)clk.textContent=clkTxt;
  const tv=$('uiTimeV');
  if(tv)tv.textContent=clkTxt;
  if(!scrubbing){const te=$('uiTime');if(te)te.value=(timeOfDay*24).toFixed(2);}
}

/* ================= BOOT ================= */
async function genAll(){
  rng=mulberry32(SEED);
  setOverlay(0.02,'Bootstrapping the grid… terrain');await genTerrain();setOverlay(0.10);
  setOverlay(0.12,'…carving the channel');await genRiverAndCanals();setOverlay(0.18);
  setOverlay(0.20,'…raising the firewall');await genWalls();setOverlay(0.26);
  setOverlay(0.28,'…laying out streets');await genStreets();setOverlay(0.34);
  setOverlay(0.36,'…cutting plots');await genDistricts();setOverlay(0.44);
  setOverlay(0.46,'…erecting spires');await genLandmarks();setOverlay(0.60);
  setOverlay(0.62,'…building arcologies');await genHouses();setOverlay(0.70);
  setOverlay(0.72,'…arching skyways');await genBridges();setOverlay(0.76);
  setOverlay(0.78,'…wiring the neon');await genLanterns();setOverlay(0.82);
  setOverlay(0.84,'…planting bioluminescence');await genTrees();setOverlay(0.90);
  setOverlay(0.92,'…filling hydro farms');await genRice();setOverlay(0.94);
}
async function boot(){
  overlayEl.bar=$('bar');overlayEl.txt=$('ovText');
  $('seedLabel').textContent='seed '+SEED;
  renderer=new THREE.WebGLRenderer({antialias:true,powerPreference:'high-performance'});
  renderer.setSize(window.innerWidth,window.innerHeight);
  renderer.setPixelRatio(Math.min(window.devicePixelRatio||1,1));
  renderer.shadowMap.enabled=true;
  renderer.shadowMap.type=THREE.PCFSoftShadowMap;
  renderer.toneMapping=THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure=1.0;
  document.body.appendChild(renderer.domElement);
  scene=new THREE.Scene();
  scene.fog=new THREE.FogExp2(0x1a0f2e,0.0013);
  camera=new THREE.PerspectiveCamera(50,window.innerWidth/window.innerHeight,0.5,6000);
  camera.position.set(260,190,330);
  controls=new OrbitControls(camera,renderer.domElement);
  controls.target.set(0,30,0);
  controls.enableDamping=true;controls.dampingFactor=0.07;
  controls.minDistance=30;controls.maxDistance=900;
  controls.minPolarAngle=0.1;controls.maxPolarAngle=1.5;
  controls.update();
  // reflection probe: the water shader mirrors the scene from this cube camera
  cubeRT=new THREE.WebGLCubeRenderTarget(settings.quality==='low'?64:256);
  cubeCam=new THREE.CubeCamera(2,4000,cubeRT);
  cubeCam.position.set(0,16,0);
  scene.add(cubeCam);
  waterUni.uEnv.value=cubeRT.texture;
  buildLighthouseBeam();
  // materials for chunk meshes
  solidMat=new THREE.MeshLambertMaterial({vertexColors:true});
  solidMat.onBeforeCompile=sh=>{
    sh.uniforms.uNightLit=windowGlow;
    sh.vertexShader=sh.vertexShader
      .replace('#include <common>','#include <common>\nattribute float aWinLit;\nvarying float vWinLit;')
      .replace('#include <begin_vertex>','#include <begin_vertex>\nvWinLit=aWinLit;');
    sh.fragmentShader=sh.fragmentShader
      .replace('#include <common>','#include <common>\nuniform float uNightLit;\nvarying float vWinLit;')
      .replace('vec3 totalEmissiveRadiance = emissive;','vec3 totalEmissiveRadiance = emissive + vec3(0.55,0.8,1.0)*2.0*vWinLit*uNightLit;');
  };
  glowMat=new THREE.MeshBasicMaterial({vertexColors:true});
  // neon power logic: by day every tube is dark glass; at night they light and
  // a bright chase runs UP the facades like the LED walls of the big cities
  glowMat.onBeforeCompile=sh=>{
    sh.uniforms.uNeonGlow=neonGlow;
    sh.uniforms.uNeonTime=neonTime;
    sh.vertexShader=sh.vertexShader
      .replace('#include <common>','#include <common>\nvarying vec3 vNeonW;')
      .replace('#include <begin_vertex>','#include <begin_vertex>\nvNeonW=(modelMatrix*vec4(transformed,1.0)).xyz;');
    sh.fragmentShader=sh.fragmentShader
      .replace('#include <common>','#include <common>\nuniform float uNeonGlow;\nuniform float uNeonTime;\nvarying vec3 vNeonW;')
      .replace('#include <color_fragment>',`#include <color_fragment>
        float nite=uNeonGlow;
        float lum=dot(diffuseColor.rgb,vec3(0.3333));
        vec3 offCol=mix(vec3(lum),diffuseColor.rgb,0.22)*0.09+vec3(0.010,0.012,0.018);
        float band=fract(vNeonW.y*0.052-uNeonTime*0.50);
        float chase=smoothstep(0.36,0.0,1.0-band);
        float flick=0.88+0.12*sin(uNeonTime*6.3+vNeonW.y*2.1+vNeonW.x*0.7);
        vec3 litCol=diffuseColor.rgb*(0.72+1.05*chase)*flick;
        diffuseColor.rgb=mix(offCol,litCol,clamp(nite*1.15,0.0,1.0));`);
  };
  addToScene=(bucket,ci,cj,d)=>{
    const geo=makeChunkGeometry(d,bucket==='solid');
    const mesh=new THREE.Mesh(geo,bucket==='solid'?solidMat:glowMat);
    mesh.castShadow=bucket==='solid';
    mesh.receiveShadow=bucket==='solid';
    scene.add(mesh);
  };
  // world generation
  await genAll();
  setOverlay(0.95,'Building the city… meshing');
  const stats=await meshWorld(p=>setOverlay(0.95+0.04*p));
  // water, sky, life, post, panel
  scene.add(buildSea());
  scene.add(buildInlandWater());
  buildSkyAndLights();
  buildCreatures();
  buildHoloAds();
  buildPost();
  buildPanel();
  bindKeys();
  window.addEventListener('resize',onResize);
  if(window.innerWidth<700){applyQuality('low');$('uiQuality').value='low';}
  setOverlay(1,'Done');
  const ov=$('overlay');
  ov.classList.add('done');
  setTimeout(()=>ov.remove(),800);
  lastActive=performance.now();
  requestAnimationFrame(loop);
  // test/debug hook
  window.__city={stats,SEED,get info(){return{calls:renderer.info.render.calls,triangles:renderer.info.render.triangles};},
    get cam(){return{p:camera.position.toArray().map(v=>Math.round(v)),t:controls.target.toArray().map(v=>Math.round(v)),summit,summitG:groundAt(summit[0],summit[1])};}};
}
if(typeof window!=='undefined'&&typeof document!=='undefined'){
  boot().catch(err=>{
    console.error(err);
    const t=document.getElementById('ovText');
    if(t)t.textContent='Failed to build the city: '+(err&&err.message?err.message:err);
  });
}