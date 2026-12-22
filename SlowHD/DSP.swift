import Foundation
import Accelerate
/// Read-only audio that may sit in an array's copy or in a song's lazily filled memory.
struct Samples:RandomAccessCollection{
 let base:UnsafePointer<Float>,count:Int,owner:AnyObject
 var startIndex:Int{0}
 var endIndex:Int{count}
 @inline(__always) subscript(_ i:Int)->Float{base[i]}
 init(base:UnsafePointer<Float>,count:Int,owner:AnyObject){self.base=base;self.count=count;self.owner=owner}
 init(_ a:[Float]){let o=Store(a.count);a.withUnsafeBufferPointer{if let p=$0.baseAddress{o.p.update(from:p,count:a.count)}};self.init(base:UnsafePointer(o.p),count:a.count,owner:o)}
 @inline(__always) func withUnsafeBufferPointer<R>(_ f:(UnsafeBufferPointer<Float>)->R)->R{f(UnsafeBufferPointer(start:base,count:count))}
 func part(_ r:Range<Int>)->Samples{Samples(base:base+r.lowerBound,count:r.count,owner:owner)}
 private final class Store{let p:UnsafeMutablePointer<Float>;init(_ n:Int){p=UnsafeMutablePointer<Float>.allocate(capacity:Swift.max(1,n))};deinit{p.deallocate()}}
}
struct Clip{
 var ch:[Samples],hz:Double
 var n:Int{ch[0].count}
 init(ch:[Samples],hz:Double){self.ch=ch;self.hz=hz}
 init(ch:[[Float]],hz:Double){self.init(ch:ch.map{Samples($0)},hz:hz)}
}
typealias Bins=UnsafeMutablePointer<Float>
/// One complex FFT carries both stereo channels (L in re, R in im). Works on raw memory: this is the hot path.
final class StereoFFT{
 let n:Int,half:Int,setup:vDSP_DFT_Setup,back:vDSP_DFT_Setup,window:[Float]
 private let a:Bins,b:Bins,c:Bins,d:Bins,block:UnsafeMutableRawPointer
 var span:Range<Int> // bins anyone looks at; the rest is skipped
 private var shapes=[Int:[Float]]()
 /// Hann of any even length up to n, centred; the rest of the frame is zero padding.
 func shape(_ w:Int)->[Float]{
 if w>=n{return window};if let s=shapes[w]{return s}
 let s=(0..<w).map{Float(0.5-0.5*cos(2*Double.pi*Double($0)/Double(w)))};shapes[w]=s;return s
 }
 init(_ n:Int){
 self.n=n;half=n/2+1;span=0..<n/2+1
 setup=vDSP_DFT_zop_CreateSetup(nil,vDSP_Length(n),.FORWARD)!;back=vDSP_DFT_zop_CreateSetup(setup,vDSP_Length(n),.INVERSE)!
 window=(0..<n).map{Float(0.5-0.5*cos(2*Double.pi*Double($0)/Double(n)))}
 // vDSP rounds differently on differently aligned memory; 32 bytes past a page is where Swift arrays put it, and all published scores used that
 let gap=4*n+33*64,whole=UnsafeMutableRawPointer.allocate(byteCount:4*gap,alignment:16384);block=whole
 func part(_ i:Int)->Bins{let p=(whole+i*gap+32).bindMemory(to:Float.self,capacity:n);p.initialize(repeating:0,count:n);return p}
 a=part(0);b=part(1);c=part(2);d=part(3)
 }
 deinit{vDSP_DFT_DestroySetup(setup);vDSP_DFT_DestroySetup(back);block.deallocate()}
 /// Spectrum of the windowed frame centred on `centre`, phase referenced to the centre.
 func analyse(_ x:Clip,_ centre:Int,_ s:inout Spec,_ width:Int=1<<30){
 let win=shape(width),m=win.count,first=centre-m/2,len=x.n,lo=max(0,-first),hi=min(m,len-first)
 if m<n||lo>0||hi<m{vDSP_vclr(a,1,vDSP_Length(n));vDSP_vclr(b,1,vDSP_Length(n))}
 win.withUnsafeBufferPointer{w in for (ch,o) in [(0,a),(1,b)]{x.ch[ch].withUnsafeBufferPointer{y in // the second half of the window goes first
 let w=w.baseAddress!,y=y.baseAddress!
 if lo<min(hi,m/2){vDSP_vmul(y+first+lo,1,w+lo,1,o+n-m/2+lo,1,vDSP_Length(min(hi,m/2)-lo))}
 let z=max(lo,m/2);if z<hi{vDSP_vmul(y+first+z,1,w+z,1,o+z-m/2,1,vDSP_Length(hi-z))}}}}
 vDSP_DFT_Execute(setup,a,b,c,d)
 s.edit{r0,r1,i0,i1 in for k in span{
 let m=(n-k)&(n-1)
 r0[k]=0.5*(c[k]+c[m]);i0[k]=0.5*(d[k]-d[m]);r1[k]=0.5*(d[k]+d[m]);i1[k]=0.5*(c[m]-c[k])}}
 }
 private func inverse(_ s:Spec,_ bins:Range<Int>){
 if bins.count<half{vDSP_vclr(c,1,vDSP_Length(n));vDSP_vclr(d,1,vDSP_Length(n))}
 s.look{r0,r1,i0,i1 in for k in bins{
 let end=k==0||k==n/2,lr=r0[k],li=end ? 0:i0[k],rr=r1[k],ri=end ? 0:i1[k]
 c[k]=lr-ri;d[k]=li+rr;if !end{c[n-k]=lr+ri;d[n-k]=rr-li}}}
 vDSP_DFT_Execute(back,c,d,a,b)
 }
 /// Windowed overlap-add into out, frame centred at `centre`.
 func overlapAdd(_ s:Spec,_ centre:Int,_ out:inout [[Float]],_ norm:inout [Float],_ width:Int){
 inverse(s,0..<half)
 let win=shape(width),m=win.count,g=1/Float(n),first=centre-m/2,len=norm.count,lo=max(0,-first),hi=min(m,len-first);guard lo<hi else{return}
 win.withUnsafeBufferPointer{win in norm.withUnsafeMutableBufferPointer{norm in for i in lo..<hi{norm[first+i]+=win[i]*win[i]}}
 for (ch,o) in [(0,a),(1,b)]{out[ch].withUnsafeMutableBufferPointer{y in for i in lo..<hi{y[first+i]+=o[(i+n-m/2)&(n-1)]*win[i]*g}}}}
 }
 /// Overlap-add with a ready-made weight per sample and an optional gate; the caller keeps the norm.
 func place(_ s:Spec,_ centre:Int,_ out:inout [[Float]],_ weight:[Float],_ gate:[Float]?){
 inverse(s,span)
 let m=weight.count,g=1/Float(n),first=centre-m/2,len=out[0].count,lo=max(0,-first),hi=min(m,len-first);guard lo<hi else{return}
 let w=gate.map{q in (0..<m).map{weight[$0]*q[$0]*g}} ?? weight.map{$0*g}
 w.withUnsafeBufferPointer{w in for (ch,o) in [(0,a),(1,b)]{out[ch].withUnsafeMutableBufferPointer{y in for i in lo..<hi{y[first+i]+=o[(i+n-m/2)&(n-1)]*w[i]}}}}
 }
}
struct Spec{
 var re:[[Float]],im:[[Float]]
 init(_ half:Int){re=[[Float]](repeating:[Float](repeating:0,count:half),count:2);im=re}
 @inline(__always) func power(_ k:Int)->Float{re[0][k]*re[0][k]+im[0][k]*im[0][k]+re[1][k]*re[1][k]+im[1][k]*im[1][k]}
 @inline(__always) func phase(_ c:Int,_ k:Int)->Float{atan2f(im[c][k],re[c][k])}
 /// Raw access for loops over many bins: re left, re right, im left, im right.
 @inline(__always) mutating func edit(_ f:(Bins,Bins,Bins,Bins)->Void){
 re.withUnsafeMutableBufferPointer{r in im.withUnsafeMutableBufferPointer{i in r[0].withUnsafeMutableBufferPointer{r0 in r[1].withUnsafeMutableBufferPointer{r1 in i[0].withUnsafeMutableBufferPointer{i0 in i[1].withUnsafeMutableBufferPointer{i1 in
 f(r0.baseAddress!,r1.baseAddress!,i0.baseAddress!,i1.baseAddress!)}}}}}}
 }
 @inline(__always) func look(_ f:(UnsafePointer<Float>,UnsafePointer<Float>,UnsafePointer<Float>,UnsafePointer<Float>)->Void){
 re[0].withUnsafeBufferPointer{r0 in re[1].withUnsafeBufferPointer{r1 in im[0].withUnsafeBufferPointer{i0 in im[1].withUnsafeBufferPointer{i1 in f(r0.baseAddress!,r1.baseAddress!,i0.baseAddress!,i1.baseAddress!)}}}}
 }
 /// Power of a range of bins into o (same indices).
 func powers(_ bins:Range<Int>,_ o:inout [Float]){look{r0,r1,i0,i1 in o.withUnsafeMutableBufferPointer{o in for k in bins{o[k]=r0[k]*r0[k]+i0[k]*i0[k]+r1[k]*r1[k]+i1[k]*i1[k]}}}}
 mutating func clear(_ bins:Range<Int>){edit{r0,r1,i0,i1 in for p in [r0,r1,i0,i1]{vDSP_vclr(p+bins.lowerBound,1,vDSP_Length(bins.count))}}}
}
struct Rng{var s:UInt64=0x9E3779B97F4A7C15
 mutating func u()->Double{s ^= s<<13;s ^= s>>7;s ^= s<<17;return Double(s>>11)/Double(1<<53)}
 mutating func gauss()->Double{sqrt(-2*log(max(1e-12,u())))*cos(2*Double.pi*u())}}
