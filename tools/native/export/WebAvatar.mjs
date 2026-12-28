// One render surface driven by the Wang gameplay clock, never by a second RAF.
import {openLive2D} from "./live2d.mjs";
const game=document.querySelector("canvas[data-game]");
const view=document.createElement("canvas");
view.width=game.width;
view.height=game.height;
view.style.cssText="position:fixed;pointer-events:none;transform-origin:center;visibility:hidden";
game.after(view);
let latest,model,closed=false;
function render(){
  if(!latest || !model || closed)return;
  const [visible,x,y,scale,,angle]=latest;
  view.style.visibility=visible?"visible":"hidden";
  if(!visible)return;
  const bounds=game.getBoundingClientRect();
  Object.assign(view.style,{
    left:bounds.left+bounds.width*x+"px",top:bounds.top+bounds.height*y+"px",
    width:bounds.width+"px",height:bounds.height+"px",
    transform:"translate(-50%,-50%) rotate("+angle+"rad) scale("+scale+")"
  });
  model.drawPacket(latest);
}
function frame(e){latest=e.detail;render();}
window.addEventListener("be-live-frame",frame);
window.addEventListener("resize",render);
window.addEventListener("pagehide",e=>{
  if(e.persisted)return;
  closed=true;model?.dispose();view.remove();
  window.removeEventListener("be-live-frame",frame);window.removeEventListener("resize",render);
},{once:false});
openLive2D(view).then(value=>{if(closed)value.dispose();else{model=value;render();}}).catch(console.error);
