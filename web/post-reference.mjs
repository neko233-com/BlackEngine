// Independent CPU reference for be.post/1. Supply just the picture (no bars)
// in tightly packed RGBA8, ordered identically in the two GPU readbacks.
export function comparePost(src,dst,w,h,p) {
  const pixels=w*h;
  if (!Number.isInteger(w) || !Number.isInteger(h) || w<1 || h<1 ||
      src.length!==pixels*4 || dst.length!==pixels*4) throw Error("Invalid post readback size");
  const clamp=(v,hi)=>Math.max(0,Math.min(v,hi));
  const luma=(r,g,b)=>(54*r+183*g+19*b)/256;
  const radius2=(p.vignette_radius/256)**2;
  const bright=new Uint8Array(pixels);
  let brightPixels=0,changedOver4=0,sum=0,maxChannel=0;
  for (let j=0;j<pixels;j++) {
    const i=4*j;
    if (luma(src[i],src[i+1],src[i+2])>p.bloom_threshold) {
      bright[j]=1;
      brightPixels++;
    }
  }
  const rgb=[0,0,0];
  for (let y=0;y<h;y++) for (let x=0;x<w;x++) {
    const i=4*(y*w+x);
    rgb.fill(0);
    // Two 3x3 box filters on the thresholded highlights yield a 5x5 tent.
    for (let dy=-2;dy<=2;dy++) for (let dx=-2;dx<=2;dx++) {
      const j=clamp(y+dy,h-1)*w+clamp(x+dx,w-1);
      if (!bright[j]) continue;
      const weight=(3-Math.abs(dx))*(3-Math.abs(dy));
      for (let c=0;c<3;c++) rgb[c]+=src[4*j+c]*weight;
    }
    for (let c=0;c<3;c++) {
      let v=Math.min(255,src[i+c]+rgb[c]*p.bloom_strength/(81*256));
      if (p.tonemap) v=v*255/(v+255);
      rgb[c]=clamp((v-128)*p.contrast/256+128+p.brightness,255);
    }
    const grey=luma(...rgb);
    const d2=((2*x+1-w)**2+(2*y+1-h)**2)/(w*w+h*h);
    const fade=radius2===1 ? 0 : clamp((d2-radius2)/(1-radius2),1);
    const factor=1-fade*p.vignette_strength/256;
    let changed=false;
    for (let c=0;c<3;c++) {
      const expected=Math.round((grey+(rgb[c]-grey)*p.saturation/256)*factor);
      const error=Math.abs(dst[i+c]-expected);
      if (!(error<=1)) throw Error(`Post at ${x},${y} RGB[${c}]: expected ${expected}, got ${dst[i+c]}`);
      maxChannel=Math.max(maxChannel,error);
      sum+=error;
      if (Math.abs(dst[i+c]-src[i+c])>4) changed=true;
    }
    if (changed) changedOver4++;
  }
  return {pixels,brightPixels,changedOver4,meanAbsRGB:sum/(pixels*3),maxChannel};
}
