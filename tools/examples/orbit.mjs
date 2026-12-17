// Original static-mesh fixtures. Run explicitly from BlackEngine to regenerate the GLBs.
// Seven mesh-space material groups share one model origin, plus an independent pedestal.
import {writeFileSync} from 'node:fs';
const pi=Math.PI;
for(const night of [false,true]){
  const groups=Array.from({length:8},()=>({pos:[],norm:[],idx:[]}));
  function surface(group,u,v,point) {
    const {pos,norm,idx}=groups[group];
    const start=pos.length/3;
    for(let j=0;j<=v;j++){
      for(let i=0;i<=u;i++){
        const [p,n]=point(i/u,j/v);
        pos.push(...p);
        const len=Math.hypot(...n);
        norm.push(...n.map(x=>x/len));
        if(i&&j){
          const k=start+j*(u+1)+i, a=k-u-2;
          idx.push(a,k-u-1,k, a,k,k-1);
        }
      }
    }
  }
  function egg(g,x,y,z,w,h,d,roll=0,detail=16){
    const c=Math.cos(roll),s=Math.sin(roll);
    const rot=([a,b,f])=>[a*c-b*s,b*c+a*s,f];
    surface(g,detail,detail/2,(u,v)=>{
      const t=2*pi*u, b=(v-0.5)*pi;
      const a=Math.cos(t)*Math.cos(b),e=Math.sin(b),f=-Math.sin(t)*Math.cos(b);
      const p=rot([a*w,e*h,f*d]);
      return [[p[0]+x,p[1]+y,p[2]+z],rot([a/w,e/h,f/d])];
    });
  }
  function ring(g,y,r,size,tilt=0){
    const c=Math.cos(tilt),s=Math.sin(tilt);
    surface(g,48,8,(u,v)=>{
      const t=u*pi*2,b=v*pi*2,rad=r+size*Math.cos(b),x=Math.cos(t),z=-Math.sin(t);
      const p=size*Math.sin(b);
      return [[x*rad*c-p*s,y+x*rad*s+p*c,z*rad],
        [x*Math.cos(b)*c-Math.sin(b)*s,x*Math.cos(b)*s+Math.sin(b)*c,z*Math.cos(b)]];
    });
  }
  // Pearl cockpit, visor, orbital beacon.
  egg(0,0,0.15,0,1.03,.82,.79,0,36);
  egg(1,0,.13,.485,.872,.584,.41,0,32);
  egg(4,0,-.53,0,.59,.45,.50);
  egg(1,0,-.86,0,.36,.15,.34);
  ring(2,-.92,.26,.05);
  egg(2,0,-1.07,0,.14,.26,.14);
  ring(3,night?1.58:1.27,night?.89:.69,.045,night?-.21:.14);
  for(const side of [-1,1]){
    // ear, hinge, eye, catchlight and cheek
    egg(1,side*.99,.08,0,.20,.39,.37);
    egg(4,side*1.09,.1,0,.16,.32,.29);
    egg(4,side*.76,night?.98:.78,-.06,night?.15:.215,night?.61:.4,.16,-side*(night?.16:.53));
    egg(2,side*.355,.18,.86,.085,.185,.06,side*.08);
    egg(5,side*.375,.25,.9,.038,.046,.025);
    egg(3,side*.535,-.058,.795,.094,.032,.041);
    egg(0,side*.842,-.62,.01,.223,.376,.23,-side*.59);
    egg(2,side*.97,-.72,.14,.07,.102,.052,-side*.56);
    for(let i=0;i<(night?5:3);i++){
      const x=1.52-i*.045,y=.05-i*.175;
      egg(i%2?3:0,side*x,y,-.24,.55-i*.064,.096,.18,side*(.65-i*.17));
    }
    if(night) {
      ring(6,-1.1,1.73,.027,side*.31);
      egg(6,side*1.81,.98,-.45,.10,.16,.10);
    }
  }
  egg(3,0,-.19,.85,.103,.055,.045);
  egg(6,0,-.56,.495,.132,.15,.072);
  egg(2,0,-.54,.545,.063,.083,.03);
  egg(7,0,-.14,0,2.42,.2,2.42,0,32);
  ring(7,-.08,2.38,.092);
  ring(7,.03,2.03,.036);
  const doc={asset:{version:'2.0',generator:'BlackEngine Orbit'},scene:0,scenes:[{nodes:groups.map((_,i)=>i)}],
    nodes:[],meshes:[],buffers:[],bufferViews:[],accessors:[]};
  const pieces=[];
  let size=0;
  function attribute(data,type,position=false){
    const index=doc.accessors.length;
    const bytes=Buffer.from(data.buffer);
    doc.bufferViews.push({buffer:0,byteOffset:size,byteLength:bytes.length,target:type==='SCALAR'?34963:34962});
    const a={bufferView:index,componentType:type==='SCALAR'?5123:5126,count:data.length/(type==='SCALAR'?1:3),type};
    if(position){
      a.min=[0,1,2].map(i=>Math.min(...data.filter((_,k)=>k%3===i)));
      a.max=[0,1,2].map(i=>Math.max(...data.filter((_,k)=>k%3===i)));
    }
    doc.accessors.push(a);
    pieces.push(bytes);
    size+=bytes.length;
    if(size%4){pieces.push(Buffer.alloc(4-size%4));size+=4-size%4;}
    return index;
  }
  groups.forEach(({pos,norm,idx},i)=>{
    const attributes={POSITION:attribute(new Float32Array(pos),'VEC3',true),NORMAL:attribute(new Float32Array(norm),'VEC3')};
    doc.meshes.push({primitives:[{attributes,indices:attribute(new Uint16Array(idx),'SCALAR')}]});
    doc.nodes.push({mesh:i});
  });
  doc.buffers.push({byteLength:size});
  const text=JSON.stringify(doc),meta=Buffer.from(text.padEnd(Math.ceil(text.length/4)*4));
  const header=(...nums)=>{const b=Buffer.alloc(nums.length*4);nums.forEach((v,i)=>b.writeUInt32LE(v,i*4));return b;};
  const bytes=Buffer.concat([header(0x46546c67,2,28+meta.length+size,meta.length,0x4e4f534a),meta,header(size,0x004e4942),...pieces]);
  writeFileSync('assets/models/'+(night?'lunar':'orbit')+'.glb',bytes);
  console.log(night?'lunar':'orbit',bytes.length,'bytes',groups.reduce((n,g)=>n+g.idx.length/3,0),'triangles');
}
