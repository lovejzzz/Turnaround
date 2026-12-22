import Foundation
import Accelerate
/// A pass that can also transpose: stretched by `rate / factor`, then read `factor` times as fast. Sample k is source time from + k * rate.
final class Pitched{
 private let pass:Pass,factor:Double,half:Int,taps:Int
 private var table=[Float](),held:[[Float]],base:Int,k=0 // held[c][0] is stretched sample `base`
 private static let phases=1024
 init(_ song:Song,_ rate:Double,_ steps:Int,from p:Int){
 factor=pow(2,Double(steps)/12);pass=Pass(song,rate/factor,from:p)
 // windowed sinc, 16 zero crossings to a side, closing below the new Nyquist frequency when going up
 let cut=steps==0 ? 1:min(1,1/factor)*0.94;half=steps==0 ? 0:Int(ceil(16/cut));taps=2*half
 held=[[Float]](repeating:[Float](repeating:0,count:half),count:2);base = -half
 guard steps != 0 else{return}
 table.reserveCapacity((Pitched.phases+1)*taps)
 for q in 0...Pitched.phases{ // weights of the samples floor(x)-half+1 ... floor(x)+half
 let u=Double(q)/Double(Pitched.phases);var row=[Double]()
 for j in 0..<taps{let d=Double(j-half+1)-u,w=d/Double(half),z=Double.pi*cut*d
 row.append(abs(w)>=1 ? 0:(abs(z)<1e-9 ? 1:sin(z)/z)*(0.42+0.5*cos(Double.pi*w)+0.08*cos(2*Double.pi*w)))}
 let s=row.reduce(0,+);table+=row.map{Float($0/s)}
 }
 }
 func take(_ count:Int)->[[Float]]{
 if taps==0{return pass.take(count)}
 let last=Int(Double(k+count-1)*factor)+half+1,more=last-(base+held[0].count)+1
 if more>0{let x=pass.take(more);held[0]+=x[0];held[1]+=x[1]}
 var out=[[Float]](repeating:[Float](repeating:0,count:count),count:2)
 table.withUnsafeBufferPointer{w in for c in 0..<2{held[c].withUnsafeBufferPointer{h in for i in 0..<count{
 let x=Double(k+i)*factor,n=Int(x),q=(x-Double(n))*Double(Pitched.phases),m=Int(q),u=Float(q-Double(m)),p=h.baseAddress!+(n-half+1-base);var a:Float=0,b:Float=0
 vDSP_dotpr(p,1,w.baseAddress!+m*taps,1,&a,vDSP_Length(taps));vDSP_dotpr(p,1,w.baseAddress!+(m+1)*taps,1,&b,vDSP_Length(taps));out[c][i]=a+(b-a)*u}}}}
 k+=count;let drop=max(0,min(held[0].count,Int(Double(k)*factor)-half-base));for c in 0..<2{held[c].removeFirst(drop)};base+=drop
 return out
 }
}
