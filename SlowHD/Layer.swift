import Foundation
import Accelerate
/// Second version. One clock for the whole song: output time t always shows source time t*rate.
/// At an onset every partial is fresh, ending or continuing. Fresh and ending partials are cut there (the attack plays at full
/// speed and no window straddles it); continuing partials keep their long windows and never notice the onset.
/// A pass renders from any point of the song onwards, block by block.
final class Pass{
 private let layers:[Layer]
 init(_ song:Song,_ rate:Double,from p:Int=0){layers=song.cfg.bands.indices.map{Layer(song,$0,rate,p)}}
 func take(_ count:Int)->[[Float]]{
 var parts=[[[Float]]](repeating:[],count:layers.count);let lock=NSLock()
 DispatchQueue.concurrentPerform(iterations:layers.count){i in let o=self.layers[i].take(count);lock.lock();parts[i]=o;lock.unlock()}
 var out=parts[0];for p in parts.dropFirst(){for c in 0..<2{vDSP_vadd(out[c],1,p[c],1,&out[c],1,vDSP_Length(count))}}
 return out
 }
}
/// One frequency band.
private final class Layer{
 struct Cut{var rest:Clip,from:Int,on:[Bool]}          // the sound around an onset without its continuing partials; bins that continue
 struct Part{var lead:Int,tail:Int,core:Int,grain:Int,from:Int,to:Int,mask:Mask?,own:[Float]}
 struct Job{var part:Int?,cut:Int?,c:Int,w:Int,exact=false,left:Int?=nil,right:Int?=nil} // part nil: continuing partials
 let song:Song,x:Clip,cfg:Config,b:Band,band:Int,rate:Double,total:Int,f:StereoFFT,n:Int,half:Int,v1:Slow,edge:Int
 var at:[Int],known:Int,best=[Int:[Float]]() // note starts found so far, closed by the end of the song; sections searched; window lengths by section
 var cuts=[Int:Cut](),parts=[Int:Part](),rng=Rng(),last=[Int:Spec](),weights=[Int:(w:[Float],gain:Float)]()
 var X:Spec,A:Spec,B:Spec,N:Spec
 // where rendering has got to
 var t:Int,before:Int,made:Int,i=0,Y:Spec,sum:[[Float]],norm:[Float]
 init(_ song:Song,_ band:Int,_ rate:Double,_ p:Int){
 self.song=song;x=song.clip;cfg=song.cfg;self.band=band;b=song.cfg.bands[band];self.rate=rate;total=Int(Double(song.clip.n)/rate);n=b.n;f=StereoFFT(b.n);half=f.half
 var q=cfg;q.onsets=false;v1=Slow(x,q);edge=Int(0.003*x.hz)
 let first=max(0,p-Int(2*x.hz));at=[first,x.n];known=song.section(first) // two seconds back, any earlier attack has long joined the clock
 X=Spec(half);A=X;B=X;N=X;Y=X
 made=Int(Double(p)/rate);t=p==0 ? -1024:made-n/2;before=t
 norm=[Float](repeating:0,count:Layer.block+2*n+4096);sum=[norm,norm]
 let df=x.hz/Double(n),slack=max(500,b.lo*0.3) // room for wide attack lobes and the 250 Hz noise median
 f.span=max(0,Int((b.lo-slack)/df))..<min(half,Int((min(b.hi,x.hz)+slack)/df)+2)
 }
 var count:Int{at.count-1}
 /// Keeps the list of notes complete for at least one section past the source time being read.
 func grow(_ c:Int){
 while known<=min(song.sections-1,song.section(c)+1){
 parts[count-1]=nil;at.removeLast() // the last note was open-ended until now
 for v in song.onsets(known) where v>at[0]+Int(0.03*x.hz)&&v<x.n-Int(0.03*x.hz)&&v>at.last!+Int(0.012*x.hz){at.append(v)}
 at.append(x.n);known+=1}
 }
 func out(_ i:Int)->Int{i>=count ? total:Int(Double(at[i])/rate)}
 func wide(_ c:Int)->Int{
 let k=max(0,min(x.n/1024,c/1024)),s=k/song.steps
 let w=best[s] ?? {let w=song.widths(s,band,v1,f);best=best.filter{abs($0.key-s)<3};best[s]=w;return w}()
 return max(1024,min(n,Int(w[k-s*song.steps])/256*256))
 }

 // MARK: what happens at an onset
 func cut(_ i:Int)->Cut{
 if let c=cuts[i]{return c}
 let v=at[i],E=wide(v),w=max(1024,min(E,min(v-at[i-1],at[i+1]-v)-edge)/256*256),s=w/8
 var P=Spec(half),Q=P,P1=P,Q1=P
 f.analyse(x,v-edge-w/2,&P,w);f.analyse(x,v-edge-w/2-s,&P1,w);f.analyse(x,v+edge+w/2,&Q,w);f.analyse(x,v+edge+w/2+s,&Q1,w)
 let p=v1.peaks(P,half,f.span.lowerBound,f.span.upperBound),q=v1.peaks(Q,half,f.span.lowerBound,f.span.upperBound),wp=p.peak.map{v1.advance(P1,P,v1.pick(P,$0),$0,s,n)}
 var top:Float=0;for k in q.peak{top=max(top,Q.power(k))}
 let m0=part(i-1).mask.map{$0.row($0.count-1)},m1=part(i).mask?.row(0)
 var on=[Bool](repeating:false,count:half),j=0
 for k in q.peak where Q.power(k)>1e-8*top{
 if let m0,let m1,min(m0[k],m1[k])<0.5{continue}
 let om=v1.advance(Q,Q1,v1.pick(Q,k),k,s,n),slack=max(Float(2*Double.pi*5/x.hz),cfg.slack*om),reach=max(n/w,Int(1.2*cfg.slack*Float(k)))
 while j<p.peak.count,p.peak[j]<k-reach{j+=1}
 var z=j,hit = -1,gap=slack;while z<p.peak.count,p.peak[z]<=k+reach{let d=abs(wp[z]-om);if d<gap{gap=d;hit=z};z+=1}
 guard hit>=0 else{continue};let k0=p.peak[hit],r=Q.power(k)/P.power(k0)
 guard r<cfg.rise,r>0.2 else{continue}
 let pad=max(n/E,Int(cfg.pad*Float(k)));for m in max(0,min(k,k0)-pad)...min(half-1,max(k,k0)+pad){on[m]=true}
 }
 // Continuing partials as a signal of their own, taken away from the original: what is left is only what changes here.
 let R=n+4096,from=v-R;var h=[[Float]](repeating:[Float](repeating:0,count:2*R),count:2),norm=h[0],rest=h
 var c=v-R-E/2;while c<=v+R+E/2{
 f.analyse(x,c,&P,E);let q=v1.peaks(P,half,f.span.lowerBound,f.span.upperBound);for j in q.peak.indices where !on[q.peak[j]]{P.clear(q.edge[j]..<q.edge[j+1])}
 if q.peak.isEmpty{P=Spec(half)};f.overlapAdd(P,c-from,&h,&norm,E);c+=E/8}
 for ch in 0..<2{rest[ch].withUnsafeMutableBufferPointer{o in x.ch[ch].withUnsafeBufferPointer{y in h[ch].withUnsafeBufferPointer{h in norm.withUnsafeBufferPointer{w in for k in 0..<2*R{let g=k+from;o[k]=(g>=0&&g<y.count ? y[g]:0)-h[k]/max(0.5,w[k])}}}}}}
 let o=Cut(rest:Clip(ch:rest,hz:x.hz),from:from,on:on);cuts[i]=o;return o
 }
 func part(_ i:Int)->Part{
 if let p=parts[i]{return p}
 let end=min(at[i+1],at[i]+Int(4*x.hz)),gap=end-at[i],fit=Int(cfg.fit*Double(gap)),core=max(1024,min(cfg.cap,fit)/256*256),lead=i==0 ? 0:core/2+edge,tail=i==count-1 ? 0:min(core,cfg.tail)/2+edge
 let grain=max(core,min(wide((at[i]+end)/2),fit)/256*256),mid=(at[i]+end)/2
 // noise is measured and sampled only where its window stays inside the note
 let lo=i==0 ? 0:min(mid,at[i]+edge+grain/2),hi=i==count-1 ? at[i+1]:max(mid,at[i+1]-edge-grain/2)
 let p=Part(lead:lead,tail:tail,core:core,grain:grain,from:lo,to:hi,mask:(cfg.noise&&b.noise) ? Mask(x,f,lo,hi,grain):nil,own:[]);parts[i]=p;return p
 }
 /// Where the changing partials of note i are read at output time t: full speed through the attack, then easing back onto the clock.
 func read(_ i:Int,_ t:Int)->(c:Int,exact:Bool){
 let p=part(i),u=t-out(i);if i>0&&u<=p.lead{return (at[i]+u,true)}
 var c=Double(t)*rate;let ease=rate*0.5,lo=Double(i>0 ? min(at[i]+p.lead,at[i+1]):0),hi=max(lo,Double(at[i+1]-p.tail))
 if i>0{c=max(c,lo+Double(u-p.lead)*ease)};if i<count-1{c=min(c,hi-Double(out(i+1)-t)*ease)}
 return (Int(min(hi,max(lo,c))),false)
 }

 // MARK: frames
 func jobs(_ i:Int,_ t:Int)->[Job]{
 let clock=max(0,min(x.n-1,Int(Double(t)*rate))),r=read(i,t),p=part(i)
 let dl=i>0 ? r.c-at[i]:1<<30,dr=i<count-1 ? at[i+1]-r.c:1<<30
 if r.exact{return [Job(part:i,cut:i,c:r.c,w:p.core,exact:true)]+continuing(i,i,clock)}
 let d=min(dl,dr),w=wide(r.c),room=2*(d-edge)
 if d==1<<30||(room>=w&&abs(r.c-clock)<Int(0.002*x.hz)){return [Job(part:i,cut:nil,c:r.c,w:w)]}
 let side=dl<=dr ? i:i+1
 return [Job(part:i,cut:side,c:r.c,w:max(1024,min(w,room)/256*256))]+continuing(i,side,clock)
 }
 /// Partials that sail through onset `side`, grouped by the nearest onsets where they did start or stop.
 func continuing(_ i:Int,_ side:Int,_ c:Int)->[Job]{
 let w=wide(c),reach=w/2+edge,on=cut(side).on
 let l=stride(from:(side==i ? i:i+1)-1,to:0,by:-1).prefix{c-at[$0]<reach}.map{($0,cut($0).on)},q=stride(from:side+1,to:count,by:1).prefix{at[$0]-c<reach}.map{($0,cut($0).on)}
 var seen=Set<[Int]>(),o=[Job](),was=(-2,-2);let k0=max(1,Int(b.lo*0.95*Double(n)/x.hz)),k1=min(half-1,Int(min(b.hi*1.05,x.hz/2)*Double(n)/x.hz))
 for k in k0..<k1 where on[k]{let a=l.first{!$0.1[k]}?.0 ?? -1,z=q.first{!$0.1[k]}?.0 ?? -1
 if (a,z)==was{continue};was=(a,z);if seen.insert([a,z]).inserted{
 var c1=c,w1=w;let lo=a<0 ? -(1<<30):at[a]+edge,hi=z<0 ? 1<<30:at[z]-edge
 w1=max(1024,min(w1,2*(c-lo),2*(hi-c))/256*256);if a>=0{c1=max(c1,lo+w1/2)};if z>=0{c1=min(c1,hi-w1/2)}
 o.append(Job(part:nil,cut:side,c:c1,w:w1,left:a,right:z))}}
 limits=(l,q);return o
 }
 var limits=([(Int,[Bool])](),[(Int,[Bool])]())
 func weight(_ s:Int,_ w:Int)->(w:[Float],gain:Float){
 if let q=weights[s<<20|w]{return q};let a=f.shape(s),z=f.shape(w);var o=[Float](repeating:0,count:s),e:Float=0,g:Float=0
 for k in 0..<s{let y=z[k+(w-s)/2];o[k]=y>1e-6 ? a[k]*a[k]/y:0;e+=a[k]*a[k];g+=o[k]*o[k]};let r=(o,sqrtf(e/g));weights[s<<20|w]=r;return r
 }
 /// Spectrum of one job with phases carried on from the previous frame of its note.
 func turn(_ j:Job,_ note:Int,_ dt:Int,_ Y:inout Spec){
 let src=j.part != nil ? j.cut.map{cut($0)}:nil,s=src?.rest ?? x,c=j.c-(src?.from ?? 0)
 for ch in 0..<2{vDSP_vclr(&Y.re[ch],1,vDSP_Length(half));vDSP_vclr(&Y.im[ch],1,vDSP_Length(half))}
 f.analyse(s,c,&X,j.w);let lo=Float(2*Double.pi*b.lo/x.hz),hi=Float(min(10,2*Double.pi*b.hi/x.hz))
 if j.exact,let i=j.part{ // plain playback: one fixed set of bins, no rotation
 if parts[i]!.own.isEmpty{
 var g=[Float](repeating:0,count:half),P=Spec(half),Q=P;let a=at[i]+parts[i]!.lead-(src?.from ?? 0),h=j.w/8;f.analyse(s,a,&P,j.w);f.analyse(s,a+h,&Q,j.w)
 let q=v1.peaks(P,half,f.span.lowerBound,f.span.upperBound);for z in q.peak.indices{let w=v1.advance(P,Q,v1.pick(P,q.peak[z]),q.peak[z],h,n);if w>=lo&&w<hi{for m in q.edge[z]..<q.edge[z+1]{g[m]=1}}};parts[i]!.own=g}
 let g=parts[i]!.own;for ch in 0..<2{vDSP_vmul(X.re[ch],1,g,1,&Y.re[ch],1,vDSP_Length(half));vDSP_vmul(X.im[ch],1,g,1,&Y.im[ch],1,vDSP_Length(half))};return}
 let h=j.w/8;f.analyse(s,c-h/2,&A,j.w);f.analyse(s,c-h/2+h,&B,j.w)
 let q=v1.peaks(X,half,f.span.lowerBound,f.span.upperBound),was=last[note],on=j.part==nil ? cut(j.cut!).on:[]
 for z in q.peak.indices{
 let p=q.peak[z],ch=v1.pick(X,p),w=v1.advance(A,B,ch,p,h,n);guard w>=lo&&w<hi else{continue}
 if j.part==nil{guard on[p],(limits.0.first{!$0.1[p]}?.0 ?? -1)==j.left!,(limits.1.first{!$0.1[p]}?.0 ?? -1)==j.right! else{continue}}
 var th:Float=0;if let was,was.power(p)>1e-4*X.power(p){th=remainderf(was.phase(ch,p)+w*Float(dt)-X.phase(ch,p),2*Float.pi)}
 let cr=cosf(th),ci=sinf(th)
 let bins=q.edge[z]..<q.edge[z+1];X.look{x0,x1,u0,u1 in Y.edit{y0,y1,v0,v1 in for m in bins{y0[m]=x0[m]*cr-u0[m]*ci;v0[m]=x0[m]*ci+u0[m]*cr;y1[m]=x1[m]*cr-u1[m]*ci;v1[m]=x1[m]*ci+u1[m]*cr}}}
 }
 }
 static let block=8192
 /// The next samples, at most one block.
 func take(_ count:Int)->[[Float]]{
 while t<made+count+n/2,t<total+1024{step()}
 let o=(0..<2).map{ch in (0..<count).map{sum[ch][$0]*(1/max(0.5,norm[$0]))}},rest=norm.count-count
 for ch in 0..<2{sum[ch].withUnsafeMutableBufferPointer{let p=$0.baseAddress!;p.update(from:p+count,count:rest);vDSP_vclr(p+rest,1,vDSP_Length(count))}}
 norm.withUnsafeMutableBufferPointer{let p=$0.baseAddress!;p.update(from:p+count,count:rest);vDSP_vclr(p+rest,1,vDSP_Length(count))}
 made+=count;return o
 }
 /// One synthesis frame.
 private func step(){
 let fade=Int(0.003*x.hz);grow(max(0,Int(Double(t)*rate)))
 while i<count-1,t>=out(i+1){i+=1;cuts=cuts.filter{$0.key>i-6};parts=parts.filter{$0.key>=i-1};last=last.filter{$0.key>=i-1}}
 var list=jobs(i,t),s=list.map{$0.w}.min()!
 // neighbours whose sound still reaches this frame
 if i<count-1,t+max(s,part(i+1).core)/2>=out(i+1)-fade{let j=jobs(i+1,t)[0];list.append(j);s=min(s,j.w)}
 if i>0,t-s/2<out(i),last[i-1] != nil{let r=read(i-1,t);list.append(Job(part:i-1,cut:i,c:r.c,w:max(1024,min(part(i-1).core,cfg.tail))));s=min(s,list.last!.w)}
 let held=continuingSum(list,i,t-before,s)
 let win=f.shape(s)
 for j in list where j.part != nil{
 let k=j.part!;turn(j,k,t-before,&Y)
 if last[k]==nil{last[k]=Spec(half)}
 for ch in 0..<2{vDSP_vadd(Y.re[ch],1,held.re[ch],1,&last[k]!.re[ch],1,vDSP_Length(half));vDSP_vadd(Y.im[ch],1,held.im[ch],1,&last[k]!.im[ch],1,vDSP_Length(half))}
 let q=weight(s,j.w);if !j.exact{air(j,k,q.gain,&Y)}
 let a=t-s/2;var g:[Float]?=nil
 if (k>0&&a<out(k))||(k<count-1&&a+s>out(k+1)-fade){let u0=out(k),u1=out(k+1);g=(0..<s).map{z in let m=a+z;var w:Float=1
 if k>0{w=m<=u0-fade ? 0:m<u0 ? 0.5-0.5*cosf(Float.pi*Float(m-u0+fade)/Float(fade)):1}
 if k<count-1{w*=m>=u1 ? 0:m>=u1-fade ? 0.5+0.5*cosf(Float.pi*Float(m-u1+fade)/Float(fade)):1};return w}}
 f.place(Y,t-made,&sum,q.w,g)}
 norm.withUnsafeMutableBufferPointer{o in win.withUnsafeBufferPointer{w in let a=t-made-s/2;for z in max(0,-a)..<max(max(0,-a),min(s,o.count-a)){o[a+z]+=w[z]*w[z]}}}
 before=t;t+=s/8
 }
 func continuingSum(_ list:[Job],_ i:Int,_ dt:Int,_ s:Int)->Spec{
 var held=Spec(half);for j in list where j.part==nil{
 turn(j,i,dt,&Y);for ch in 0..<2{vDSP_vadd(Y.re[ch],1,held.re[ch],1,&held.re[ch],1,vDSP_Length(half));vDSP_vadd(Y.im[ch],1,held.im[ch],1,&held.im[ch],1,vDSP_Length(half))}
 f.place(Y,t-made,&sum,weight(s,j.w).w,nil)}
 return held
 }
 /// Noisy bins: fade the frozen part out and put fresh noise, sampled nearby, in its place.
 func air(_ j:Job,_ i:Int,_ gain:Float,_ Y:inout Spec){
 let p=part(i);guard let mask=p.mask else{return}
 let lo=p.from,z=max(lo,min(p.to,j.c+Int((rng.u()-0.5)*Double(j.w/2))));f.analyse(x,z,&N,p.grain)
 let row=mask.row(min(mask.count-1,max(0,(j.c-lo+mask.hop/2)/mask.hop))),boost=sqrtf(8*Float(n)/Float(p.grain))*gain
 let k0=Int(b.lo*Double(n)/x.hz),k1=min(half,Int(min(b.hi,x.hz/2)*Double(n)/x.hz)+1)
 let span=f.span;var rng=self.rng;N.look{n0,n1,m0,m1 in Y.edit{y0,y1,v0,v1 in row.withUnsafeBufferPointer{row in for k in span{let s=row[k];if s>=1{continue}
 y0[k]*=s;v0[k]*=s;y1[k]*=s;v1[k]*=s;guard k>=k0&&k<k1 else{continue}
 let r=Float(rng.u()*2*Double.pi),v=sqrtf(1-s*s)*boost,nr=cosf(r)*v,ni=sinf(r)*v
 y0[k]+=n0[k]*nr-m0[k]*ni;v0[k]+=n0[k]*ni+m0[k]*nr;y1[k]+=n1[k]*nr-m1[k]*ni;v1[k]+=n1[k]*ni+m1[k]*nr}}}};self.rng=rng
 }
}
