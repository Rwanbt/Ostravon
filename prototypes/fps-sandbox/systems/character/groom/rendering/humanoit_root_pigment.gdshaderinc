// Humanoit b802c2a8429c640fa871c23e3491e76a5778f9f4, src/hair-studio/root-pigment.js
// https://github.com/azakhary/humanoit (rootPigmentGLSL; Godot decimals, renamed local color to avoid uniform collision).
// MIT License
//
// Copyright (c) 2026 Avetis Zakharyan and Humanoit contributors
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.
// Pass rootSpan and the rest distance in metres. Cards use seed 0.5,
// fine fibers use a stable seed in [0,1]. All colors are linear RGB.
// In a Runtime archive with guideRootLengths, use the linked guide's
// length for lengths.x. Cards use the mean of their lock's fibers.
float hairGrowth(vec2 lengths,float arc,float id,float seed){
  float start=lengths.x*(0.77+0.32*fract(id*0.618034)+0.15*seed);
  return lengths.x<=0.0?1.0:smoothstep(start,start+lengths.y,arc);
}
vec3 hairPigment(vec3 tint,vec3 accent,float weight,vec3 rootDye,float grow){
  vec3 dyed_color=mix(tint,accent,weight);
  // Mix optical densities to hold the dark tones through the transition.
  if(grow>=1.0)return dyed_color;
  if(grow<=0.0)return rootDye;
  return exp(mix(log(max(rootDye,vec3(0.0001))),log(max(dyed_color,vec3(0.0001))),grow));
}
