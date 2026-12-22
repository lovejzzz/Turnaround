import Foundation
import Accelerate
/// Analysis shared by the stretcher: onset candidates, spectral peaks, tonal share, window lengths.
struct Band{var lo:Double,hi:Double,n:Int,noise:Bool,short:Int=2048}
struct Config{
 var bands=[Band(lo:0,hi:350,n:16384,noise:false,short:4096),Band(lo:350,hi:2200,n:8192,noise:true,short:4096),Band(lo:2200,hi:1e9,n:4096,noise:true,short:2048)]
 var onsets=true,noise=true,carry=true,fit=0.45,adapt=true,patch=8,gain=0.7,fresh=0.15,cap=4096,split=0.3,rise:Float=1.15,tail=2048,slack:Float=0.035,pad:Float=0.016 // cap: longest window beside an attack; 1024 slows grace notes better but roughens legato turns
}
final class Slow{
 let x:Clip,cfg:Config
 var ffts=[Int:StereoFFT](),rng=Rng()
 var onsets=[Int](),found=[[Int]]()
 init(_ x:Clip,_ cfg:Config){
 self.x=x;self.cfg=cfg
 if cfg.onsets{ // every band votes, all bands share the result: a note and its overtones must move together
 for (i,b) in cfg.bands.enumerated().reversed(){
 let o=Slow.detect(x,b);found.insert(o,at:0)
 for v in o where !onsets.contains(where:{abs($0-v)<Int((i==0 ? 0.09:0.05)*x.hz)}){onsets.append(v)}
 }
 onsets=onsets.sorted().filter(confirm)
 }
 }
 /// A flux peak counts as an attack only if some band really gains partials that were not sounding before it.
 func confirm(_ v:Int)->Bool{
 let n=4096,f=fft(n),pad=n/2+Int(0.003*x.hz);guard v>pad,v<x.n-pad else{return true}
 var A=Spec(f.half),B=Spec(f.half);f.analyse(x,v-pad,&B);f.analyse(x,v+pad,&A)
 let q=peaks(A,f.half),df=x.hz/Double(n);var fresh=[Double](repeating:0,count:cfg.bands.count),all=fresh
 for j in q.peak.indices{
 let p=q.peak[j],hz=Double(p)*df,w=1+Int(0.02*Double(p));var was:Float=0;for k in max(0,p-w)...min(f.half-1,p+w){was=max(was,B.power(k))}
 let e=Double(A.power(p)),b=cfg.bands.lastIndex{$0.lo<=hz}!;all[b]+=e;if e>2.5*Double(was){fresh[b]+=e}
 }
 let sum=all.reduce(0,+);return all.indices.contains{all[$0]>1e-4*sum && fresh[$0]>cfg.fresh*all[$0]}
 }
 func fft(_ n:Int)->StereoFFT{if let f=ffts[n]{return f};let f=StereoFFT(n);ffts[n]=f;return f}

 // MARK: onset detection — log spectral flux in ~1/3-octave cells, then refined on the waveform
 static func detect(_ x:Clip,_ b:Band,close:Bool=false)->[Int]{
 let hz=x.hz,low=b.hi<500,n=low ? 4096:1024,hop=low ? 256:128,lag=low ? 6:4
 let f=StereoFFT(n);var s=Spec(f.half);let frames=x.n/hop
 var edges=[Int](),e=max(b.lo,40.0);let top=min(b.hi,hz*0.4)
 while e<top{let k=Int(e*Double(n)/hz);if edges.last != k{edges.append(k)};e*=low ? 1.12:1.26};edges.append(Int(top*Double(n)/hz)+1)
 let cells=edges.count-1;var y=[[Float]](repeating:[Float](repeating:0,count:cells),count:frames)
 var pw=[Float](repeating:0,count:f.half);f.span=edges[0]..<min(f.half,edges.last!+1)
 for t in 0..<frames{f.analyse(x,t*hop,&s);s.powers(f.span,&pw);for c in 0..<cells{var p:Float=0;for k in edges[c]..<max(edges[c]+1,edges[c+1]){p+=pw[k]};y[t][c]=p}}
 var mean=[Float](repeating:0,count:cells);for t in 0..<frames{for c in 0..<cells{mean[c]+=y[t][c]/Float(frames)}}
 var flux=[Float](repeating:0,count:frames)
 for t in 0..<frames{for c in 0..<cells{y[t][c]=10*log10f(y[t][c]+0.003*mean[c]+1e-12)}}
 for t in lag..<frames{var v:Float=0;for c in 0..<cells{v+=min(18,max(0,y[t][c]-y[t-lag][c]))};flux[t]=v/Float(cells)}
 let span=Int(0.12*hz)/hop,near=Int(0.025*hz)/hop;var picks=[Int](),last = -1<<30
 let gap=Int((low ? 0.09:0.05)*hz)
 // band-passed copy for timing
 var h=[Float](repeating:0,count:x.n),a=0.0,z=0.0;let ka=1-exp(-2*Double.pi*max(20,b.lo)/hz),kz=1-exp(-2*Double.pi*min(b.hi,15000)/hz)
 x.ch[0].withUnsafeBufferPointer{l in x.ch[1].withUnsafeBufferPointer{r in h.withUnsafeMutableBufferPointer{h in for i in 0..<h.count{let v=Double(l[i]+r[i]);z+=kz*(v-z);a+=ka*(z-a);let q=z-a;h[i]=Float(q*q)}}}}
 var sum=[Double](repeating:0,count:x.n+1);for i in 0..<x.n{sum[i+1]=sum[i]+Double(h[i])}
 let w=Int((low ? 0.018:0.004)*hz)
 for t in lag..<max(lag,frames-1){
 let lo=max(0,t-near),hi=min(frames-1,t+near);guard flux[t]==flux[lo...hi].max()! else{continue}
 let med=flux[max(0,t-span)...min(frames-1,t+span)].sorted();let m=med[med.count/2]
 guard flux[t]>m*1.6+1.6 else{continue}
 var best=0.0,at=t*hop
 let c0=max(w,t*hop-n/2),c1=min(x.n-w-1,t*hop+n/2)
 if c0<c1{for i in stride(from:c0,to:c1,by:8){let r=(sum[i+w]-sum[i]+1e-9)/(sum[i]-sum[i-w]+1e-9)*sqrt(sum[i+w]-sum[i]+1e-12);if r>best{best=r;at=i}}}
 at=max(0,at-Int(0.001*hz))
 if close || at-last>gap{picks.append(at);last=at}
 }
 return picks
 }

 // MARK: spectral helpers
 struct Peaks{var peak:[Int],edge:[Int]}
 func peaks(_ s:Spec,_ half:Int,_ a:Int=0,_ z:Int=1<<30)->Peaks{
 let end=min(half,z);var p=[Float](repeating:0,count:half),o=[Int](),e=[a];s.powers(a..<end,&p)
 p.withUnsafeBufferPointer{p in
 var top:Float=0;for k in a..<end{top=max(top,p[k])};let floor=top*1e-10
 var k=max(2,a);while k<end-2{if p[k]>floor && p[k]>p[k-1] && p[k]>=p[k+1] && p[k]>p[k-2] && p[k]>=p[k+2]{o.append(k)};k+=1}
 for i in 1..<max(1,o.count){var m=o[i-1];for q in o[i-1]...o[i] where p[q]<p[m]{m=q};e.append(m)}}
 e.append(end);return Peaks(peak:o,edge:e)
 }
 func pick(_ s:Spec,_ k:Int)->Int{
 let l=s.re[0][k]*s.re[0][k]+s.im[0][k]*s.im[0][k],r=s.re[1][k]*s.re[1][k]+s.im[1][k]*s.im[1][k];return l>=r ? 0:1
 }

 /// Tonal share for a whole note at once.
 func tonal(_ f:StereoFFT,_ lo:Int,_ hi:Int,_ width:Int)->(hop:Int,mask:[[Float]]){
 let m=Mask(x,f,lo,hi,width);return (m.hop,(0..<m.count).map{m.row($0)})
 }
 /// Window length per 1024 samples of source time, for a range of such steps: whichever length packs the band's energy into the fewest bins.
 func widths(_ b:Band,_ f:StereoFFT,_ range:Range<Int>?=nil)->(hop:Int,w:[Float]){
 let hop=1024,count=x.n/hop+1,want=range ?? 0..<count;var options=[Int](),w=b.short;while w<=b.n{options.append(w);w*=2}
 if !cfg.adapt || options.count==1{return (hop,[Float](repeating:Float(b.n),count:want.count))}
 let k0=max(2,Int(b.lo*Double(f.n)/x.hz)),k1=min(f.half-1,Int(min(b.hi,8000)*Double(f.n)/x.hz));var S=Spec(f.half),pw=[Float](repeating:0,count:f.half)
 let r=cfg.patch,s=4,first=max(0,want.lowerBound-r-s),end=min(count,want.upperBound+r+s)
 var energy=[[Double]](repeating:[Double](repeating:0,count:end-first),count:options.count),cube=energy
 for (o,w) in options.enumerated(){for t in first..<end{f.analyse(x,t*hop,&S,w);S.powers(k0..<k1+1,&pw);var e=1e-12,c=1e-36;for k in k0...k1{let p=Double(pw[k]);e+=p;c+=p*p*p};energy[o][t-first]=e;cube[o][t-first]=c}}
 // Normalised over a whole time-frequency patch, so smearing in time costs as much as smearing in frequency.
 func pick(_ t:Int)->Float{
 let v=options.indices.map{o->Double in let z=max(0,t-r)-first...min(count-1,t+r)-first,e=energy[o][z].reduce(0,+);return -0.5*log(cube[o][z].reduce(0,+)/(e*e*e))}
 var o=0;while o+1<v.count,v[o]-v[o+1]>cfg.gain*log(2.0){o+=1};return log2f(Float(options[o]))}
 let from=max(0,want.lowerBound-s),raw=(from..<min(count,want.upperBound+s)).map(pick)
 return (hop,want.map{t in let q=raw[max(0,t-s)-from...min(count-1,t+s)-from];return powf(2,q.reduce(0,+)/Float(q.count))})
 }
 /// radians per sample at a bin, from two frames H apart (unwrapped around the bin centre)
 func advance(_ a:Spec,_ b:Spec,_ ch:Int,_ k:Int,_ H:Int,_ n:Int)->Float{
 let expect=2*Float.pi*Float(k)/Float(n);let e=2*Float.pi*Float((k*H)%n)/Float(n)
 return expect+remainderf(b.phase(ch,k)-a.phase(ch,k)-e,2*Float.pi)/Float(H)
 }
}
/// Tonal share per bin over one note, medians confined to the note so neighbours cannot leak in.
/// Worked out a page at a time, so a long note costs nothing up front.
final class Mask{
 let hop:Int,count:Int
 private let x:Clip,f:StereoFFT,lo:Int,width:Int,r:Int,v:Int,page=48
 private var mags=[Int:[Float]](),rows=[Int:[Float]](),s:Spec
 init(_ x:Clip,_ f:StereoFFT,_ lo:Int,_ hi:Int,_ width:Int){
 self.x=x;self.f=f;self.lo=lo;self.width=width;hop=width/4;count=max(1,(hi-lo)/hop+1);r=max(2,Int(0.12*x.hz)/hop);v=max(4,Int(250*Double(f.n)/x.hz));s=Spec(f.half)
 }
 func row(_ j:Int)->[Float]{if let m=rows[j]{return m};work(j/page*page);return rows[j]!}
 /// Both medians slide by one value at a time over a sorted window, so their cost hardly depends on the window length.
 private func work(_ a:Int){
 let b=min(count,a+page),q0=max(0,a-1-r),q1=min(count-1,b-1+r),half=f.half,span=f.span,first=span.lowerBound,step=max(1,v/12),size=max(2*r+3,2*v/step+3)
 mags=mags.filter{$0.key>=q0&&$0.key<=q1};rows=rows.filter{$0.key>=a-page&&$0.key<a}
 for q in q0...q1 where mags[q]==nil{f.analyse(x,lo+q*hop,&s,width);var m=[Float](repeating:0,count:half);s.powers(span,&m);mags[q]=m}
 let near=(q0...q1).map{mags[$0]!},n1=b-a;var level=[Float](repeating:0,count:span.count*n1),line=[Float](repeating:0,count:near.count)
 let c=Bins.allocate(capacity:size);defer{c.deallocate()};var n=0
 func add(_ z:Float){var q=n-1;while q>=0,c[q]>z{c[q+1]=c[q];q-=1};c[q+1]=z;n+=1}
 func drop(_ z:Float){var q=0;while c[q] != z{q+=1};n-=1;while q<n{c[q]=c[q+1];q+=1}}
 for k in span{for q in near.indices{line[q]=near[q][k]}
 n=0;let before=min(count-1,a-1+r);if before>=q0{for q in q0...before{add(line[q-q0])}}
 for j in a..<b{if j+r<count{add(line[j+r-q0])};if j-r>0{drop(line[j-r-1-q0])};level[(k-first)*n1+j-a]=c[n/2]}}
 for j in a..<b{var m=[Float](repeating:1,count:half);near[j-q0].withUnsafeBufferPointer{g in m.withUnsafeMutableBufferPointer{m in
 func put(_ k:Int){let h=level[(k-first)*n1+j-a],u=c[n/2],z=h/(h+u+1e-20);m[k]=z<=0.72 ? 0:z>=0.88 ? 1:{let q=sinf(Float.pi/2*(z-0.72)/0.16);return q*q}()}
 for k in first..<max(first,min(v,span.upperBound)){n=0;var q=0;while q<=min(half-1,k+v){add(g[q]);q+=step};put(k)} // window cut off at zero
 for s in 0..<step{var k=max(first,v)+s;guard k<span.upperBound else{break}
 n=0;var top=k-v;while top<=min(half-1,k+v){add(g[top]);top+=step};put(k);k+=step
 while k<span.upperBound{drop(g[k-v-step]);if top<=min(half-1,k+v){add(g[top]);top+=step};put(k);k+=step}}
 }};rows[j]=m}
 }
}
