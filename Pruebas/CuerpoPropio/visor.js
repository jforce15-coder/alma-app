// El visor de la figura propia (Alma/Recursos/Cuerpo/cuerpo-visor.js) con un motor de mentira: en Body gira suave, no salta al cambiar
// de rumbo y al volver queda como la dejó el dedo.   node Pruebas/CuerpoPropio/visor.js
let mal=0;const fs=require('fs'),vm=require('vm');let raf=[],ang=0,saltos=[],oyen={};
const c={addEventListener:(k,f)=>oyen[k]=f,innerWidth:400,document:{getElementById:()=>({})},Math,Number,Map,Object,Promise,Error,requestAnimationFrame:f=>{raf.push(f);return raf.length},cancelAnimationFrame:()=>{raf=[]},
fetch:async u=>({ok:true,json:async()=>({piezas:[]}),arrayBuffer:async()=>new ArrayBuffer(0)})};c.window=c;c.webkit={messageHandlers:{cuerpo:{postMessage(){}}}};
c.CuerpoAlma={abre:async()=>({gira(d){ang+=d;saltos.push(Math.abs(d))},acerca(){},quieto(){},pulso(){},respira(){},pausa(){},suelta(){}})};
vm.runInNewContext(fs.readFileSync(__dirname+'/../../Alma/Recursos/Cuerpo/cuerpo-visor.js','utf8'),c);
let t=1000;const corre=s=>{for(let i=0;i<s*60;i++){t+=1000/60;const q=raf;raf=[];q.forEach(f=>f(t))}};
setTimeout(()=>{const V=c.visor,ok=(b,m)=>{if(!b)mal=1;console.log((b?'✓ ':'✗ ')+m)},b={quieto:false,pausa:false,aire:[0,0,0,0]};
V.pon({...b,giro:0});corre(1);ok(ang===0&&raf.length===0,'quieta no gira ni gasta cuadros');
V.pon({...b,giro:-.9});corre(.5);const medio=ang;let lejos=0;for(let i=0;i<180;i++){corre(1/60);lejos=Math.min(lejos,ang)}ok(Math.abs(ang+.9)<1e-9&&lejos>-.9001&&medio<0&&medio>-.9&&Math.max(...saltos)<.04&&raf.length===0,'gira 0,9 suave y para ('+Math.max(...saltos).toFixed(3)+')');
oyen.pointerdown({pointerId:1,clientX:0,clientY:0});oyen.pointermove({pointerId:1,clientX:40,clientY:0});oyen.pointerup({pointerId:1});const dedo=.1*Math.PI;
V.pon({...b,giro:0});corre(.4);V.pon({...b,giro:-.9});corre(.3);V.pon({...b,giro:0});corre(4);ok(Math.abs(ang-dedo)<1e-9&&Math.max(...saltos.filter(x=>Math.abs(x-dedo)>1e-9))<.05,'cambia de rumbo sin saltar y al volver queda como la dejó el dedo');
V.pon({...b,quieto:true,giro:-.9});ok(Math.abs(ang-dedo+.9)<1e-9&&!raf.length,'en calma va de una vez');
V.pon({...b,giro:NaN});corre(3);ok(Math.abs(ang-dedo)<1e-9,'un número raro no la mueve');V.suelta();corre(1);process.exit(mal)},50);
