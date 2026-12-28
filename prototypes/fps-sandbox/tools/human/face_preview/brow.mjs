/* Humanoit b802c2a: portrait/brows.js, pigment.js and surface.js
MIT License

Copyright (c) 2026 Avetis Zakharyan and Humanoit contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
*/
export const {PI,sin,cos,sqrt,abs,pow,max,min,exp}=Math
export const TAU=2*PI
export const sat=x=>min(1,max(0,x))
export const lerp=(a,b,t)=>a+(b-a)*t
export const smooth=(a,b,x)=>{const t=sat((x-a)/(b-a));return t*t*(3-2*t)}
export const sq=x=>x*x
export const bell=x=>exp(-x*x)
export const spot=(x,y,cx,cy,w,h)=>exp(-sq((x-cx)/w)-sq((y-cy)/h))
export function random(seed){
  return ()=>{
    seed=(Math.imul(seed,1664525)+1013904223)>>>0
    return seed/4294967296
  }
}
export function browY(t,m,side){
  const arch=sin(PI*t*.877)
  return 23.6+5.08*arch-1.41*t-1.48*pow(t,5)-m*(1.36+2.02*arch)
    +side*(.46*bell((t-.62)/.4)-.39*bell((t-.13)/.27))
}
export function browWidth(t,m){
  return (2.37+1.06*m)*(.81+.22*sin(PI*t))*(1-.746*smooth(.51,1.08,t))
}


const guides=208,cluster=3,segments=6
const strands=2*guides*cluster
const vertices=2*(segments+1)*strands
export function browStyle(options,m,anatomy){
  const length=sat((options.browLength||0)*.01)
  const soft=sat((options.browSoftness||0)*.01)
  const start=11.65-1.1*length
  const span=42.8+8.9*length
  const density=options.browDensity??68
  // The generated curve always owns the complete shadow and fill mask.
  const sides=['right','left'].map(side=>{
    const amount=k=>Math.max(-1,Math.min(1,(anatomy?.[side]?.[k]||0)/100))
    // Leave room on the temple for the longest individual strands.
    return {start:3.4*amount('hairStart'),shift:.105*amount('hairApex'),drop:3.15*amount('hairTail'),
      end:(7-4*length)*amount('hairEnd'),head:3.5*amount('hairHead'),peak:3.1*amount('hairPeak'),
      dip:2*amount('hairDip'),bend:amount('hairBend'),inner:amount('hairInnerWidth'),middle:amount('hairMidWidth'),outer:amount('hairOuterWidth'),
      body:amount('hairBodyY'),brush:amount('hairBrush'),tuft:amount('hairTuft'),
      gauge:amount('hairGauge'),fan:amount('hairFan'),spread:amount('hairSpread')}
  })
  const fidelity=options.faceFidelity===true?options:null
  return {length,soft,strength:1,start,span,m,density,sides,fidelity,
    key:[m,density,length,soft,...sides.flatMap(Object.values),!!fidelity].join('/')}
}
function pathX(t,side,b){
  const a=b.sides[+(side>0)]
  return b.start+b.span*t+a.start*(1-t)+a.end*t
}
function pathY(t,side,b){
  const {shift,drop,head,peak,bend,body,dip}=b.sides[+(side>0)]
  // Measure from the first follicles, independently of the arch position.
  const inner=dip*smooth(.21,.05,t)
  t-=shift*4*t*(1-t)
  const arch=bell((t-.65)/.23)
  const lift=body*3.8*bell((t-.32)/.29)+head*smooth(.55,.02,t)+peak*arch+1.5*bend*(bell((t-.65)/.105)-.55*arch)
  return browY(t,b.m,side)+lift-inner-drop*smooth(.54,1,t)+.6*arch+.42+b.length*(.58*Math.sin(Math.PI*t)-3.3*smooth(.53,1.04,t))
}
function width(t,b,side){
  const a=b.sides[+(side>0)]
  const fullness=lerp(lerp(a.inner,a.middle,smooth(.1,.53,t)),a.outer,smooth(.56,.92,t))
  // Widen the follicle field independently of individual fibre calibre.
  // Ease off before the temple where the tail fan owns the width.
  const spread=1+(.62-.22*b.m)*a.spread*(1-.85*smooth(.44,.9,t))
  return browWidth(t,b.m)*(1.19+.15*b.soft+(.33+.1*b.length)*smooth(.66,.98,t))*(1+.38*fullness)*(1+.72*a.fan*smooth(.47,.94,t))*spread
}
// Neutral millimetres, x measured outwards on either side. Both grooms,
// the cosmetic fill and the precision solver share this same fitted arch.
export function browSection(t,side,b){
  return {x:pathX(t,side,b),y:pathY(t,side,b),radius:width(t,b,side)}
}
// Sample the outer band of the same guides as the ribbons and shadow.
// Individual stray tips and pigment opacity are deliberately excluded.
export function browEnvelope(b,stations){
  const src=[]
  for(const side of [-1,1])for(const t of stations){
    const x=pathX(t,side,b),y=pathY(t,side,b),r=width(t,b,side)
    for(const edge of [1,-1])src.push(side*x*.001,1.6+(y+edge*r)*.001,0)
  }
  return new Float32Array(src)
}
export function browTint(x,y,side,b){
  const a=b.sides[+(side>0)]
  const t=(x-b.start-a.start)/(b.span+a.end-a.start)
  const d=(y-pathY(sat(t),side,b))/(width(sat(t),b,side)+.42)
  // The skin shows between separated locks, especially at the head.
  const gaps=Math.max(0,a.tuft)*(1-smooth(.11,.57,t))
  return (1-.68*gaps)*bell(1.16*d)*smooth(.006,.22+.045*b.soft,t)*smooth(1.03,.66,t)
}

// Shared topology for all styles. Geometry carries the true tapered
// silhouettes and vertex alpha so ordinary glTF viewers retain the groom.

export function browWarp(geometry,b,bind){
  const dst=new Float32Array(vertices*3)
  const colors=geometry.attributes.color
  const xs=new Float32Array(segments+1),ys=xs.slice()
  const density=sat(b.density*.01)
  let v=0
  for(const side of [-1,1]){
    const {brush,tuft,gauge,fan,spread}=b.sides[+(side>0)]
    const rand=random(side<0?3135:27752)
    const noise=()=>rand()-.5
    for(let n=0;n<guides;n++){
      const t0=.012+.923*((n+rand())/guides)
      const inner=1-smooth(.015,.27,t0),outer=smooth(.57,.98,t0)
      // Stagger the guides across the arch to avoid bald bands.
      const band=((n*.618034+.21*rand())%1)*2-1
      // Distinct growth directions at the head, body and temple. Keep
      // guide identity across edits and converge neighbors in small locks.
      const up=brush*(brush<0 ? .45 : 1)*(1-smooth(.05,.56,t0))
      // Smooth compression around unevenly spaced partings. Correlate
      // the reach and tilt within a tuft without resampling the roots.
      const phase=2*Math.PI*(t0*24+.21*Math.sin(t0*32+side))
      const lock=tuft*Math.sin(phase)
      const sweep=tuft*Math.sin(t0*83+side*3.7)
      const rise=tuft*Math.cos(t0*63+side)
      const part=Math.max(0,tuft)*(1-smooth(.19,.56,t0))
      const coverage=1-.57*part*smooth(-.9,.76,-Math.cos(phase))
      // A broad head has several rows of roots. Preserve their separation
      // into the midshaft instead of aiming every tip at the centre line.
      const rows=Math.max(0,spread)*(1-outer)
      const row=band*(.91-.44*inner*(1-rows))-.48*inner*(1-rows)
      const wave=Math.sin(38*t0+side)*.095+Math.sin(66*t0)*.06
      const guideEnd=lerp(-.06+.11*row+wave+.42*noise(),.62+.47*noise(),inner)
      const reach=lerp(7.1-3.55*outer,1.72,inner)*(.82+.39*rand())+noise()*1.72
      const arch=.08+rand()*.17
      for(let strand=0;strand<cluster;strand++){
        const stray=rand()<.057
        // One secondary hair diverges from each lock. Some roots remain
        // between clumps even at the strongest grouping setting.
        const grouping=tuft*(strand===2 ? .24 : 1)
        const t=t0+noise()*(.028+.045*inner+.015*b.soft)*(1-.62*grouping)-.0048*lock
        const root=lerp(row,-.93+.23*band+.16*rise,up)+noise()*(.52+.21*b.soft)*(1-.48*grouping)+(stray ? .21*Math.sign(row) : 0)
        const end=lerp(guideEnd,1.07+.22*band+.22*rise,up)+noise()*(.63+.17*b.soft)*(1-.38*grouping)
          +(stray ? noise()*1.21 : 0)+.24*fan*outer*band+.09*lock+.59*rows*band
        const length=reach*(.74+rand()*.54)*(1-.22*Math.abs(root))*(stray ? .79 : 1)
        const bend=arch+.21*noise()+.079*inner
        const tilt=noise()*.36
        const lift=.13+rand()*.42
        const edge=smooth(.68,1.26,Math.abs(root))
        const fullness=(1-.23*edge)*(1-.28*outer)*(1-.23*inner)
        const radius=(.035+rand()*.030)*fullness*(1+.21*b.m)*(.57+.65*density)
          *(1+.86*gauge)*(1+.34*fan*outer)*(1+.9*up)
        const shade=.43+rand()*.53
        const alpha=coverage*(.61+.25*rand())*(1+.32*gauge+.22*up+.24*fan*outer)*(stray ? .52 : 1)*(.96-.32*b.soft)
          *smooth(0,.30,density)*(.56+.57*density)*(.38+.62*smooth(.01,.19,t))*(1-.34*outer)*(1-.38*edge)
        for(let k=0;k<=segments;k++){
          const u=k/segments
          const across=t+u*((1-.66*inner*(1-u))*length/b.span*(1-.26*up)
            -(.008-.005*part)*lock+.013*fan*outer*band+.055*up*(1+.4*sweep))
          const strandY=lerp(root,end,u*(1-.41*outer))+bend*Math.sin(Math.PI*u)*(.9-.34*root)+tilt*Math.sin(2*Math.PI*u)*.15
          xs[k]=pathX(across,side,b)
          ys[k]=pathY(across,side,b)+strandY*width(across,b,side)
        }
        for(let k=0;k<=segments;k++){
          const u=k/segments
          const a=Math.max(0,k-1),c=Math.min(segments,k+1)
          const dx=xs[c]-xs[a],dy=ys[c]-ys[a]
          const taper=(.65+.35*smooth(0,.24,u))*(1-.92*u*u)
          const mass=radius*taper/Math.max(.001,Math.hypot(dx,dy))
          const h=.052+lift*Math.sin(u*2.73)
          const opacity=sat(alpha*(.25+.75*smooth(0,.33,u))*(1-.75*smooth(.57,1,u)))
          for(const s of [-1,1]){
            dst[3*v]=side*(xs[k]-s*dy*mass)*.001
            dst[3*v+1]=1.6+(ys[k]+s*dx*mass)*.001
            dst[3*v+2]=(h+s*.005)*.001
            colors.setXYZW(v++,shade,shade,shade,opacity)
          }
        }
      }
    }
  }
  colors.needsUpdate=true
  const project=bind(dst)
  return (positions,head)=>{
    project(positions,head)
    const scale=head?.scale??1
    for(let j=2;j<positions.length;j+=3)positions[j]+=dst[j]*scale
    const attr=geometry.attributes.browOffset
    for(let i=0;i<positions.length;i+=6)for(let k=i;k<i+3;k++){
      const offset=(positions[k]-positions[k+3])*.5
      attr.array[k]=offset
      attr.array[k+3]=-offset
    }
    attr.needsUpdate=true
  }
}

const rgba=[],geometry={attributes:{color:{setXYZW(i,...v){rgba.push(...v)}}}}
let coords
const style=browStyle({browDensity:92,browLength:21,browSoftness:24},.4,{left:{hairTuft:33,hairHead:4,hairGauge:12,hairSpread:25,hairTail:-24,hairOuterWidth:-14,hairPeak:-18},right:{hairTuft:33,hairHead:4,hairGauge:12,hairSpread:25,hairTail:-24,hairOuterWidth:-14,hairPeak:-18}})
browWarp(geometry,style,x=>{coords=Array.from(x)})
console.log(JSON.stringify({coords,rgba}))