import Foundation
import Accelerate
/// Onsets for the second version: the first detector finds where something starts, then every zone is split by the moment
/// each frequency cell rises, so a grace note 20-40 ms before its main note gets its own entry.
enum Onsets{
 static func find(_ x:Clip,_ cfg:Config)->[Int]{
 let hz=x.hz,n=1024,hop=64,lag=8,f=StereoFFT(n);var s=Spec(f.half);let frames=x.n/hop
 var edges=[Int](),e=350.0;while e<hz*0.4{let k=Int(e*Double(n)/hz);if edges.last != k{edges.append(k)};e*=1.2}
 let cells=edges.count-1;var y=[Float](repeating:0,count:frames*cells),mean=[Float](repeating:0,count:cells)
 var pw=[Float](repeating:0,count:f.half);f.span=edges[0]..<edges.last!+1
 for t in 0..<frames{f.analyse(x,t*hop,&s);s.powers(f.span,&pw);for c in 0..<cells{var p:Float=0;for k in edges[c]..<edges[c+1]{p+=pw[k]};y[t*cells+c]=p;mean[c]+=p/Float(frames)}}
 for t in 0..<frames{for c in 0..<cells{y[t*cells+c]=10*log10f(y[t*cells+c]+0.003*mean[c]+1e-12)}}
 func rise(_ t:Int,_ c:Int)->Float{t<lag||t>=frames ? 0:min(18,max(0,y[t*cells+c]-y[(t-lag)*cells+c]))}
 // zones: anything the per-band detectors propose, joined when closer than 50 ms
 let up=cfg.bands.filter{$0.hi>=500}.flatMap{Slow.detect(x,$0,close:true)}.sorted(),pad=Int(0.028*hz)
 var zones=[(Int,Int)]();for v in up{if let l=zones.last,v-pad<l.1{zones[zones.count-1].1=v+pad}else{zones.append((v-pad,v+pad))}}
 var o=[Int]();let sigma=0.0035*hz/Double(hop),reach=Int(3*sigma)
 for (a,b) in zones{
 let t0=max(lag,a/hop),t1=min(frames-1,b/hop);guard t1>t0 else{continue}
 var power=[Double](repeating:0,count:t1-t0+1)
 for c in 0..<cells{ // each cell votes at the instants it climbs fastest
 var t=t0;while t<=t1{let r=rise(t,c)
 if r>4{var q=t;while q<t1,rise(q+1,c)>=r-0.01,rise(q+1,c)<=r+0.01{q+=1}
 let m=(t+q)/2,isTop=(max(t0,t-6)...min(t1,q+6)).allSatisfy{rise($0,c)<=r+0.01}
 if isTop{for z in max(t0,m-reach)...min(t1,m+reach){let d=Double(z-m)/sigma;power[z-t0]+=Double(r)*exp(-0.5*d*d)}};t=q+1}else{t+=1}}
 }
 let top=power.max()!;guard top>0 else{continue}
 var picks=[Int]();for z in power.indices.sorted(by:{power[$0]>power[$1]}){
 guard power[z]>=cfg.split*top,z==0||power[z]>=power[z-1],z==power.count-1||power[z]>=power[z+1] else{continue}
 guard picks.allSatisfy({p in abs(p-z)*hop>Int(0.012*hz) && power[min(p,z)...max(p,z)].min()!<0.6*min(power[p],power[z])}) else{continue}
 picks.append(z)}
 o+=picks.map{refine(x,($0+t0)*hop)}
 }
 let low=cfg.bands.filter{$0.hi<500}.flatMap{Slow.detect(x,$0)};for v in low where !o.contains(where:{abs($0-v)<Int(0.09*hz)}){o.append(v)}
 // keep what really brings new energy, strongest first; close neighbours must prove it in short windows
 let v1=Slow(x,{var q=cfg;q.onsets=false;return q}()),g=StereoFFT(1024);var kept=[Int]()
 let found:[(at:Int,change:(octave:Double,share:Double),force:Double)]=o.map{v in let r=gain(x,v,g);return (v,r,r.octave+20*r.share)}
 for (v,r,_) in found.sorted(by:{$0.force>$1.force}){
 let d=kept.map{abs($0-v)}.min() ?? 1<<30;guard d>Int(0.012*hz) else{continue}
 if r.octave>=8||(d<Int(0.06*hz) ? r.share>0.25:v1.confirm(v)){kept.append(v)}
 }
 return kept.sorted()
 }
 /// Short-window change across an instant: largest octave gain (dB), and the share of energy sitting in cells that gained 6 dB.
 static func gain(_ x:Clip,_ c:Int,_ f:StereoFFT)->(octave:Double,share:Double){
 var A=Spec(f.half),B=Spec(f.half);f.analyse(x,c-Int(0.013*x.hz),&B);f.analyse(x,c+Int(0.013*x.hz),&A)
 var tot=0.0;for k in 2..<f.half{tot+=Double(A.power(k))}
 func cells(_ ratio:Double,_ use:(Double,Double)->Void){var e=350.0;while e<11000{let k0=Int(e*1024/x.hz),k1=max(k0+1,Int(e*ratio*1024/x.hz));var a=1e-12,b=1e-12;for k in k0..<k1{a+=Double(A.power(k));b+=Double(B.power(k))};use(a,b);e*=ratio}}
 var oct = -99.0,new=0.0,all=1e-12
 cells(2){a,b in if a>1e-4*tot{oct=max(oct,10*log10(a/b))}};cells(1.2){a,b in all+=a;if a>4*b{new+=a}}
 return (oct,new/all)
 }
 /// Steepest 3 ms energy step within 7 ms, above 300 Hz.
 static func refine(_ x:Clip,_ c:Int)->Int{
 let r=Int(0.007*x.hz),w=Int(0.003*x.hz),a=max(0,c-r-w-200),b=min(x.n,c+r+w);guard b-a>2*(r+w) else{return c}
 var z=0.0,sum=[0.0];let k=1-exp(-2*Double.pi*300/x.hz);for i in a..<b{let v=Double(x.ch[0][i]+x.ch[1][i]);z+=k*(v-z);sum.append(sum.last!+(v-z)*(v-z))}
 var best=0.0,at=c;for i in stride(from:c-r,to:c+r,by:4){let j=i-a;guard j>=w,j+w<sum.count else{continue};let after=sum[j+w]-sum[j]+1e-9,before=sum[j]-sum[j-w]+1e-9;let q=after/before*sqrt(after);if q>best{best=q;at=i}}
 return max(0,at-Int(0.001*x.hz))
 }
}
