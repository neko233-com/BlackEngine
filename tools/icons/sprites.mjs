// Project atlas source. Only the generated RGBA8 PNGs enter player builds.
import {Resvg} from '@resvg/resvg-js';
import {writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
const output=process.argv[2] || fileURLToPath(new URL('../../assets/',import.meta.url));
const glyphs = [
 '0e11131519110e','040c040404040e','0e11010204081f','1e01010e01011e','02060a121f0202',
 '1f10101e01011e','0610101e11110e','1f010204080808','0e11110e11110e','0e11110f01020c',
 '0e11111f111111','1e11111e11111e','0f10101010100f','1e11111111111e','1f10101e10101f','1f10101e101010',
 '0f10101711110f','1111111f111111','0e04040404040e','0702020212120c','11121418141211','1010101010101f',
 '111b1515111111','11191513111111','0e11111111110e','1e11111e101010','0e11111115120d','1e11111e141211',
 '0f10100e01011e','1f040404040404','1111111111110e','11111111110a04','11111115151b11','11110a040a1111',
 '11110a04040404','1f01020408101f','00040000000400'
];
const ink='12172d',white='ffffff';
const rect=(x,y,w,h,c,r=0)=>'<rect x="'+x+'" y="'+y+'" width="'+w+'" height="'+h+'" rx="'+r+'" fill="#'+c+'"/>';
const oval=(x,y,a,b,c)=>'<ellipse cx="'+x+'" cy="'+y+'" rx="'+a+'" ry="'+b+'" fill="#'+c+'"/>';
const path=(d,c,s=0)=>'<path d="'+d+'" fill="#'+c+'" stroke-linejoin="round"'+(s?' stroke="#'+ink+'" stroke-width="'+s+'"':'')+'/>';
const glint=(x,y,c)=>path('M'+x+' '+y+'l1 3 3 1-3 1-1 3-1-3-3-1 3-1Z',c);
for(const night of [false,true]){
 let svg='<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512">';
 function tile(i,s){svg+='<svg x="'+(i%16)*32+'" y="'+Math.floor(i/16)*32+'" width="32" height="32" viewBox="0 0 32 32">'+s+'</svg>'}
 const sun=night?'fe91ee':'ffc556', mint=night?'62ddff':'75ffc5', petal=night?'ac94ff':'ff94aa';
 tile(0,rect(0,0,32,32,white));
 tile(1,oval(16,16,16,15,white));
 tile(2,rect(0,0,32,32,white,6));
 // Scarf, boots, ears, hood, eye mask and brass bell.
 for(let i=0;i<2;i++)tile(3+i,
 path(i?'M15 21L2 16L4 21L1 24L13 25Z':'M13 20L2 24L6 25L4 29L14 26Z','ff3941',1.4)+
 path('M10 20L9 29L14 29L16 26L20 29L24 29L22 19Z','344b68',2)+
 path('M7 12L7 3L13 7Q17 6 20 7L27 3L26 13Q32 24 17 24Q2 23 7 12Z','c2e7ec',2)+
 path('M8 5L13 8L21 8L26 5L24 13L26 16Q12 22 7 15Z','fffaf0')+
 path('M10 8L13 10L10 11M24 8L21 10L24 11','ff856a')+
 rect(11,12,15,8,ink,4)+rect(15,14,2,4,mint,1)+rect(22,14,2,4,mint,1)+
 path('M7 19Q15 23 25 20L23 24Q14 26 8 23Z','ff454c',1)+oval(18,24,2,2,'ffdc60'));
 for(let i=0;i<3;i++){
   const c=['b47aff','ee5274','ff9b34'][i];
   const enemy=path('M10 16L1 9L2 17L5 16L5 20L11 21M22 16L31 9L30 17L27 16L27 20L21 21','695586',1.7)+
     path('M7 25Q5 7 16 7Q27 7 25 25L20 23L16 26L12 23Z',c,2)+
     oval(13,11,3,1.4,'ffe1fe')+rect(9,13,14,7,ink,4)+
     path('M11 14L15 16L14 18L11 17M21 14L17 16L18 18L21 17','ffeba9')+
     (i?path('M10 10L7 3L14 7L16 3L18 7L25 3L22 10Z','ffd45f',1):'');
   tile(5+i,enemy);
   // Reuse all fills and strokes so hit flashes keep the antialiased outline.
   tile(80+i,enemy.replace(/#[0-9a-f]{6}/gi,'#'+white));
 }
 for(let i=0;i<3;i++)tile(8+i,path('M6 11L16 3L26 11L16 29Z',[mint,sun,petal][i],2)+path('M6 11L16 4L12 11L16 25Z',white)+path('M12 11H25L16 27Z','3281b9'));
 tile(11,oval(16,16,14,14,'ff8330')+oval(16,16,11,11,'ffe554')+glint(16,12,white));
 tile(12,oval(16,16,15,15,ink)+oval(16,16,13,13,mint)+oval(16,16,10,10,'037ea8')+glint(16,9,white)+oval(11,10,3,2,white));
 tile(13,path('M16 29L4 17Q-1 1 11 4L16 8L21 4Q33 1 28 17Z','ff4764',2)+oval(9,10,3,2,white));
 tile(14,path('M16 29Q4 24 4 7L16 3L28 7Q28 24 16 29Z','6fcaff',2)+path('M16 6L25 9L16 24Z',white));
 tile(15,path('M16 5A11 11 0 1 0 27 16L22 16A6 6 0 1 1 16 10V14L26 7L16 1Z',white));
 const base=night?['312c52','352f58','38315c','332d55']:['205457','235859','255c5a','245758'];
 const moss=night?'655186':'418079',dark=night?'242143':'183d46';
 for(let i=0;i<8;i++){
   let s=rect(0,0,32,32,base[i%4]);
   for(let j=0;j<6;j++){
     let x=(i*59+j*13)%29,y=(i*17+j*23)%30;
     s+=rect(x,y,2+j%3,1,j%2?moss:dark);
   }
   if(i%2)s+=path('M5 18L3 13L6 16L8 10L8 16L12 13L9 18Z',moss);
   if(i===2||i===4)s+=rect(15,3,14,9,dark,3)+rect(15,2,14,9,base[3],3)+rect(17,2,9,1,moss);
   if(i===5)s+=oval(20,10,2,1,petal)+oval(25,7,1,2,petal)+oval(8,24,2,1,petal);
   tile(16+i,s);
 }
 tile(24,rect(0,0,32,32,dark)+rect(1,1,30,28,'35475b',4)+rect(1,1,30,20,'69768a',4)+rect(2,1,28,3,'9aa5ac')+rect(8,9,12,2,'546476'));
 let bush='';
 for(let j=0;j<8;j++){
    let x=6+j*11%21,y=7+j*5%19;
    bush+=oval(x,y+3,6,5,dark)+oval(x,y,6,5,night?'534780':'247265')+oval(x-2,y-2,3,2,night?'8372ad':'60aa73');
 }
 tile(25,bush+oval(12,14,2,2,petal)+oval(18,11,2,2,petal));
 tile(26,rect(13,2,6,27,ink)+rect(8,9,16,14,sun,4)+rect(12,10,8,12,'fff9bd',3)+rect(6,6,20,4,ink)+rect(7,22,18,3,ink));
 tile(27,glint(16,12,white));
 tile(28,rect(0,0,32,32,dark));
 glyphs.forEach((code,k)=>{
   let glyph='';
   for(let y=0;y<7;y++)for(let x=0;x<5;x++)if(parseInt(code.slice(y*2,y*2+2),16)&(16>>x))glyph+=rect(6+x*4,2+y*4,4,4,white);
   tile(32+k,glyph);
 });
 // Combat signs match the digits' 5-column grid of 4px squares.
 const bar=rect(6,14,20,4,white);
 tile(83,bar+rect(14,6,4,20,white));
 tile(84,bar);
 writeFileSync(join(output,night?'sprites-night.png':'sprites.png'),new Resvg(svg+'</svg>').render().asPng());
}
