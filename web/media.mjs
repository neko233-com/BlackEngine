// Browser-owned video decoding and audio clock. Presentation never advances
// the simulation or evaluates content from a project.
const cursors=new Set(["auto","default","none","pointer","crosshair","move","text","grab","grabbing","wait","not-allowed"]);
function mediaURL(source,extensions) {
  if(typeof source!=="string" || !source) throw Error("Expected media URL");
  const url=new URL(source,document.baseURI);
  if(!["https:","http:"].includes(url.protocol) || url.username || url.password ||
     !extensions.test(url.pathname)) throw Error("Unsupported media URL");
  return url.href;
}
export function createMedia(canvas) {
  const initial=canvas.style.cursor;
  let generation=0, current=null;
  function resetCursor(){generation++;canvas.style.cursor=initial;}
  async function setCursor(source,x=0,y=0,fallback="default"){
    const id=++generation;
    if(cursors.has(source)){canvas.style.cursor=source;return;}
    if(!cursors.has(fallback)) throw Error("Unsupported fallback cursor");
    const image=new Image();
    image.src=mediaURL(source,/\.(png|webp)$/i);
    await image.decode();
    if(id!==generation) return;
    if(image.width>128 || image.height>128 || !Number.isInteger(x) || !Number.isInteger(y) ||
       x<0 || x>=image.width || y<0 || y>=image.height) throw Error("Invalid cursor size or hotspot");
    canvas.style.cursor="url("+JSON.stringify(image.src)+") "+x+" "+y+", "+fallback;
  }
  function close(){
    if(!current) return;
    const {video,box}=current;
    current=null;
    video.pause();video.removeAttribute("src");video.load();box.remove();
  }
  function open(source,{loop=false,muted=false}={}){
    const url=mediaURL(source,/\.mp4$/i);
    close();
    const box=document.createElement("div"), video=document.createElement("video");
    const dismiss=document.createElement("button");
    box.style.cssText="position:fixed;inset:0;z-index:100;background:#000;display:grid;place-items:center";
    video.style.cssText="width:100%;height:100%;min-height:0;min-width:0;object-fit:contain";
    video.controls=true;video.playsInline=true;video.preload="metadata";
    video.loop=!!loop;video.muted=!!muted;
    dismiss.type="button";dismiss.textContent="×";
    dismiss.style.cssText="position:absolute;right:16px;top:16px;font:28px system-ui;color:white;background:#000a;border:0;width:44px;height:44px;border-radius:50%";
    const lang=navigator.language||"";
    dismiss.setAttribute("aria-label",/^zh-(HK|TW|MO|Hant)/i.test(lang)?"關閉影片":/^zh/i.test(lang)?"关闭视频":"Close video");
    dismiss.onclick=close;
    box.addEventListener("keydown",e=>{e.stopPropagation();if(e.key==="Escape")close();});
    video.onended=()=>{if(current?.video===video && !video.loop) close();};
    video.onerror=()=>{if(current?.video===video) canvas.dispatchEvent(new CustomEvent("be-video-error",{detail:video.error?.code}));};
    current={video,box};
    box.append(video,dismiss);document.body.append(box);video.src=url;video.focus();
    return video;
  }
  function play(source,options){
    const el=source ? open(source,options) : current?.video;
    if(!el) throw Error("No video loaded");
    return el.play();
  }
  function seek(seconds){
    if(!current || !Number.isFinite(seconds) || seconds<0) throw Error("Invalid video position");
    current.video.currentTime=seconds;
  }
  return {setCursor,resetCursor,open,play,pause:()=>current?.video.pause(),seek,close,
    get video(){return current?.video??null;},dispose(){close();resetCursor();}};
}
export async function installMedia(canvas,config) {
  const api=createMedia(canvas);
  window.blackEngineMedia=api;
  window.addEventListener("pagehide",event=>{
    if(event.persisted) api.pause();
    else {api.dispose();if(window.blackEngineMedia===api) delete window.blackEngineMedia;}
  });
  if(!config) return api;
  if(config.format!=="be.media/1") throw Error("Invalid media settings");
  const c=config.cursor, v=config.video;
  if(c) await api.setCursor(c.source,c.x,c.y,c.fallback);
  if(v){
    const el=api.open(v.source,v);
    if(v.autoplay) await el.play().catch(e=>{
      if(e.name!=="NotAllowedError") throw e; // Native controls remain available.
    });
  }
  return api;
}
