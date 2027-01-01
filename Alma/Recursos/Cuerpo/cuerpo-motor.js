// Motor de juguete, solo para capturas: pinta la malla estándar (CC0) con una luz. No se une.
'use strict';
window.CuerpoAlma={async abre({lienzo,cabecera,piezas,quieto,alPintar}){
const g=lienzo.getContext('webgl2',{alpha:true,antialias:true});if(!g)throw 0;const e=cabecera.piezas.find(p=>p.nombre==='piel.p').escala;
const P=new Int16Array(piezas['piel.p']),I=new Uint32Array(piezas['piel.i']),n=P.length/3,V=new Float32Array(n*3),N=new Float32Array(n*3);for(let i=0;i<n*3;i++)V[i]=P[i]*e;
for(let t=0;t<I.length;t+=3){const a=I[t]*3,b=I[t+1]*3,c=I[t+2]*3,u=[0,1,2].map(k=>V[b+k]-V[a+k]),v=[0,1,2].map(k=>V[c+k]-V[a+k]),x=[u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]];for(const q of[a,b,c])for(let k=0;k<3;k++)N[q+k]+=x[k]}
const sh=(t,s)=>{const o=g.createShader(t);g.shaderSource(o,s);g.compileShader(o);return o},p=g.createProgram();
g.attachShader(p,sh(g.VERTEX_SHADER,`#version 300 es
in vec3 p,n;uniform float a,f,z,m,l;out vec3 k,u;void main(){u=p;float c=cos(a),s=sin(a);vec3 q=vec3(c*p.x+s*p.z,p.y-m,c*p.z-s*p.x);k=normalize(vec3(c*n.x+s*n.z,n.y,c*n.z-s*n.x));gl_Position=vec4(q.x*z/f,q.y*z+l,-q.z*.2,1.);}`));
g.attachShader(p,sh(g.FRAGMENT_SHADER,`#version 300 es
precision highp float;in vec3 k,u;out vec4 o;void main(){float x=abs(u.x),y=u.y;vec3 t=vec3(.72,.56,.47);if(y>.62&&y<1.02&&x<.2)t=vec3(.10,.105,.115);else if(y>=1.02&&y<1.48&&(x<.165||y>1.2)&&!(y>1.43&&x<.085))t=vec3(.25,.275,.305);float d=max(dot(normalize(k),normalize(vec3(.6,.6,.8))),0.);o=vec4(t*(.4+.75*d),1.);}`));
g.linkProgram(p);g.useProgram(p);[['p',V],['n',N]].forEach(([k,d])=>{const b=g.createBuffer(),l=g.getAttribLocation(p,k);g.bindBuffer(g.ARRAY_BUFFER,b);g.bufferData(g.ARRAY_BUFFER,d,g.STATIC_DRAW);g.enableVertexAttribArray(l);g.vertexAttribPointer(l,3,g.FLOAT,false,0,0)});
g.bindBuffer(g.ELEMENT_ARRAY_BUFFER,g.createBuffer());g.bufferData(g.ELEMENT_ARRAY_BUFFER,I,g.STATIC_DRAW);g.enable(g.DEPTH_TEST);
let ang=.4,zo=1,aire=[0,0,0,0],vivo=true;const U=k=>g.getUniformLocation(p,k);
function pinta(){if(!vivo)return;const r=devicePixelRatio,w=innerWidth,h=innerHeight;lienzo.width=w*r;lienzo.height=h*r;g.viewport(0,0,w*r,h*r);g.clearColor(0,0,0,0);g.clear(16640);
const libre=h-aire[0]-aire[2],esc=2*libre/h/1.85*zo;g.uniform1f(U('a'),ang);g.uniform1f(U('f'),w/h);g.uniform1f(U('z'),esc);g.uniform1f(U('m'),.875);g.uniform1f(U('l'),(aire[2]-aire[0])/h);g.drawElements(g.TRIANGLES,I.length,g.UNSIGNED_INT,0);if(alPintar)alPintar()}
addEventListener('resize',pinta);pinta();return{ropa:['short','top'],pulso(){},respira(){},quieto(){},pausa(){},encuadra(a){aire=a;pinta()},gira(d){ang+=d;pinta()},acerca(k){zo*=k;pinta()},suelta(){vivo=false}}}};
