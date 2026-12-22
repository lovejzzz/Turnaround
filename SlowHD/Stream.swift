import Foundation
import AVFoundation
import Accelerate
/// Keeps peaks under the ceiling by looking 5 ms ahead. Samples come out L later; as long as nothing is too loud they come out untouched.
struct Limiter{
 static let ceiling:Float=0.985
 let L:Int
 private var held:[[Float]],at=0,low:[(Int,Float)]=[],env:Float=1,past:[Float],sum:Double,active=0,k=0,rel:Float
 init(_ hz:Double){L=Int(0.005*hz);held=[[Float]](repeating:[Float](repeating:0,count:L),count:2);past=[Float](repeating:1,count:L);sum=Double(L);rel=Float(1-exp(-1/(0.08*hz)))}
 mutating func run(_ x:inout [[Float]]){
 for i in x[0].indices{
 let l=x[0][i],r=x[1][i],p=max(abs(l),abs(r)),g=p>Limiter.ceiling ? Limiter.ceiling/p:1
 while let z=low.last,z.1>=g{low.removeLast()};low.append((k,g));if low[0].0<k-L{low.removeFirst()}
 let m=low[0].1;env=min(m,env+(1-env)*rel);if env>0.9999,m==1{env=1}
 if past[at]<1{active-=1};if env<1{active+=1};sum+=Double(env)-Double(past[at]);past[at]=env
 var gain:Float=1;if active>0{gain=Float(sum/Double(L))}else{sum=Double(L)}
 x[0][i]=held[0][at]*gain;x[1][i]=held[1][at]*gain;held[0][at]=l;held[1][at]=r;at+=1;if at==L{at=0};k+=1
 }
 }
}
/// Finished sound waiting for the sound card. One thread writes, one reads, and neither ever waits for the other.
struct Ring{
 static let size=1<<18
 let l=Bins.allocate(capacity:Ring.size),r=Bins.allocate(capacity:Ring.size)
 let count=UnsafeMutablePointer<Int>.allocate(capacity:3) // written, read, 1 once nothing more will come
 init(){count.initialize(repeating:0,count:3)}
 func free(){l.deallocate();r.deallocate();count.deallocate()}
 var written:Int{let v=count[0];OSMemoryBarrier();return v}
 var read:Int{let v=count[1];OSMemoryBarrier();return v}
 var done:Bool{let v=count[2];OSMemoryBarrier();return v==1}
 func publish(_ i:Int,_ v:Int){OSMemoryBarrier();count[i]=v}
}
/// Renders one stretch of playing (start, speed, optional loop) ahead of time on a thread of its own.
final class SlowStream{
 struct Key:Equatable{var from:Int,rate:Double,steps:Int,lo:Int,hi:Int,loops:Bool} // samples of the song; hi is where it ends or wraps
 let key:Key,ring=Ring(),hz:Double
 fileprivate let slot=UnsafeMutablePointer<Ring>.allocate(capacity:1)
 private let song:Song,first:Int,lap:Int
 var drag:Double // seconds of artificial delay per second of sound, to test a computer that cannot keep up
 private var stopped=false,wanted:Int,ready:(()->Void)?
 /// ready: called once on the main thread when `need` seconds are waiting, or everything there is
 init(_ song:Song,_ key:Key,need:Double=0.12,drag:Double=0,ready:@escaping()->Void={}){
 self.song=song;self.key=key;hz=song.clip.hz;self.drag=drag;slot.initialize(to:ring);wanted=Int(need*hz);self.ready=ready
 first=max(1,Int(Double(key.hi-key.from)/key.rate));lap=max(1,Int(Double(key.hi-key.lo)/key.rate))
 let t=Thread{[weak self] in SlowStream.work{self}};t.qualityOfService = .userInteractive;t.name="Turnaround.slow";t.stackSize=1<<20;t.start()
 }
 deinit{ring.free();slot.deallocate()}
 func cancel(){stopped=true}
 var buffered:Double{let b=Double(ring.written-ring.read)/hz;if b>0.6{deep=true};return b}
 private(set) var deep=false // has had a proper reserve
 var finished:Bool{ring.done&&ring.written==ring.read}
 var complete:Bool{ring.done}
 /// Seconds into the song at output sample k.
 func time(_ k:Int)->Double{
 if !key.loops||k<first{return min(Double(key.hi),Double(key.from)+Double(k)*key.rate)/hz}
 return (Double(key.lo)+Double((k-first)%lap)*key.rate)/hz
 }
 var position:Double{time(ring.read)}
 /// Output sample at which a moment of the song is heard, in the lap that is coming up.
 private func index(_ t:Double)->Int{
 let d=t*hz-Double(key.from);if d>=0{return Int(d/key.rate)}
 return key.loops&&d < -0.05*hz ? first+Int(max(0,t*hz-Double(key.lo))/key.rate):0
 }
 /// Seconds of finished sound after that moment; negative while rendering is still behind it.
 func ahead(_ t:Double)->Double{Double(ring.written-index(t))/hz}
 /// Only before it is heard: drop everything up to that moment.
 func skip(to t:Double){ring.publish(1,max(ring.read,min(index(t),ring.written)))}

 /// Only before it is heard: moves on by up to 12 ms so that the waves of the stream it replaces run on into this one.
 func align(with old:SlowStream){
 let W=Int(0.03*hz),D=Int(0.012*hz)
 func mix(_ q:Ring,_ from:Int,_ n:Int)->[Float]{(0..<n).map{let k=(from+$0)&(Ring.size-1);return q.l[k]+q.r[k]}}
 for _ in 0..<3{
 let a=old.ring.read,b=ring.read;guard old.ring.written-a>=W,ring.written-b>=W+D else{return}
 let x=mix(old.ring,a,W),y=mix(ring,b,W+D);var best=(-Float.infinity,0)
 for d in 0..<D{var c:Float=0,e:Float=0;y.withUnsafeBufferPointer{let p=$0.baseAddress!+d;vDSP_dotpr(x,1,p,1,&c,vDSP_Length(W));vDSP_svesq(p,1,&e,vDSP_Length(W))}
 let v=c/sqrt(e+1e-9);if v>best.0{best=(v,d)}}
 if old.ring.read==a{ring.publish(1,b+best.1);return} // else the sound card moved on meanwhile
 }
 }

 private static func work(_ me:()->SlowStream?){
 guard let s=me() else{return}
 let song=s.song,key=s.key,rate=key.rate,hz=s.hz,ring=s.ring,block=4096
 song.prepare(key.from);if key.loops{song.prepare(key.lo)}
 var limiter=Limiter(hz),pass:Pitched?=Pitched(song,rate,key.steps,from:key.from),lapNo=0,k=0,length=s.first,out=0,skip=limiter.L
 // a loop that has been rendered once is simply repeated
 let keep=key.loops&&Double(s.lap)<90*hz;var saved=[[Float]](repeating:[],count:2),whole=key.from==key.lo
 let head=Int(0.002*hz),tail=min(Int(0.008*hz),s.lap/4);var ending=false,asked=song.section(key.from)+1
 while !s.stopped{
 if ring.written-ring.read>Int(4*hz)-block{Thread.sleep(forTimeInterval:0.02);continue}
 let began=DispatchTime.now().uptimeNanoseconds
 var x:[[Float]]
 if ending{x=[[Float]](repeating:[Float](repeating:0,count:limiter.L),count:2)}else{
 let n=min(block,length-k)
 if let pass{x=pass.take(n);if keep&&whole{saved[0]+=x[0];saved[1]+=x[1]}}else{x=saved.map{Array($0[k..<k+n])}}
 if key.loops{for c in 0..<2{for i in 0..<n{let j=k+i // the seam: out in 8 ms, in at 2 ms so an attack on the one stays crisp
 if lapNo>0&&j<head{x[c][i]*=Float(j)/Float(head)};if j>=length-tail{x[c][i]*=Float(length-1-j)/Float(tail)}}}}
 k+=n
 if k==length{
 if key.loops{k=0;lapNo+=1;length=s.lap;if keep&&saved[0].count==s.lap{pass=nil}else{pass=Pitched(song,rate,key.steps,from:key.lo);whole=true;saved=[[],[]]}}else{ending=true}
 }else{ // have the next section ready before it is needed
 let next=song.section((lapNo==0 ? key.from:key.lo)+Int(Double(k)*rate))+2;if next>asked,next<song.sections{asked=next;DispatchQueue.global(qos:.userInitiated).async{_=song.onsets(next)}}}
 }
 limiter.run(&x);if skip>0{let d=min(skip,x[0].count);x=x.map{Array($0[d...])};skip-=d}
 let n=x[0].count,a=out&(Ring.size-1),h=min(n,Ring.size-a)
 for (c,p) in [(0,ring.l),(1,ring.r)]{x[c].withUnsafeBufferPointer{let q=$0.baseAddress!;(p+a).update(from:q,count:h);if h<n{p.update(from:q+h,count:n-h)}}}
 if s.drag>0{Thread.sleep(forTimeInterval:max(0,s.drag*Double(n)/hz-Double(DispatchTime.now().uptimeNanoseconds-began)/1e9))}
 out+=n;ring.publish(0,out);if ending{ring.publish(2,1)}
 if let f=s.ready,ending||out>=s.wanted{s.ready=nil;DispatchQueue.main.async(execute:f)}
 if ending{return}
 }
 }
}
/// A node that plays streams. Its render block takes no locks and allocates nothing.
final class SlowVoice{
 private struct Desk{var ring:UnsafeMutablePointer<Ring>?,open=false,fade=1,gain:Float=0,short=0}
 private let desk=UnsafeMutablePointer<Desk>.allocate(capacity:1)
 let node:AVAudioSourceNode
 private(set) var stream:SlowStream?
 private var old=[(SlowStream,Date)]() // kept until the render block has certainly let go
 init(){
 desk.initialize(to:Desk(ring:nil));let desk=self.desk
 node=AVAudioSourceNode{silence,_,frames,list in
 let out=UnsafeMutableAudioBufferListPointer(list),n=Int(frames)
 let l=out[0].mData!.assumingMemoryBound(to:Float.self),r=out[out.count>1 ? 1:0].mData!.assumingMemoryBound(to:Float.self)
 let open=desk.pointee.open;OSMemoryBarrier();var g=desk.pointee.gain
 guard open||g>0,let ring=desk.pointee.ring?.pointee else{vDSP_vclr(l,1,vDSP_Length(n));vDSP_vclr(r,1,vDSP_Length(n));silence.pointee=true;return noErr}
 let from=ring.read,have=min(n,ring.written-from),aim:Float=open ? 1:0,step=1/Float(max(1,desk.pointee.fade))
 for i in 0..<have{g=aim>g ? min(aim,g+step):max(aim,g-step);let k=(from+i)&(Ring.size-1);l[i]=ring.l[k]*g;r[i]=ring.r[k]*g}
 if have<n{ // ran dry: end softly, come back softly
 let soft=min(64,have);for i in 0..<soft{let w=Float(soft-1-i)/Float(soft);l[have-soft+i]*=w;r[have-soft+i]*=w}
 for i in have..<n{l[i]=0;r[i]=0};if open&&(!ring.done||ring.written>from+have){desk.pointee.short+=1};g=0}
 ring.publish(1,from+have);OSMemoryBarrier();desk.pointee.gain=g;return noErr
 }
 }
 deinit{stream?.cancel();desk.deallocate()}
 /// How often sound was missing when the sound card asked for it.
 var gaps:Int{desk.pointee.short}
 /// Nothing is being heard, so another stream may be put on.
 var idle:Bool{!desk.pointee.open&&desk.pointee.gain==0}
 func play(_ s:SlowStream,fade:Double){
 precondition(idle);retire();stream=s
 desk.pointee.ring=s.slot;desk.pointee.fade=max(1,Int(fade*s.hz));OSMemoryBarrier();desk.pointee.open=true
 }
 func close(fade:Double=0.03){guard let s=stream else{return};desk.pointee.fade=max(1,Int(fade*s.hz));OSMemoryBarrier();desk.pointee.open=false;s.cancel()}
 /// Fades out in 5 ms and waits, about 25 ms, until the sound card has had it. Stopping the engine in the middle of a wave would click.
 func hush(){
 close(fade:0.005);let end=Date().addingTimeInterval(0.03)
 while !idle,Date()<end{usleep(500)}
 usleep(12000)
 }
 /// Silent at once; only while the engine is not rendering.
 func drop(){close();desk.pointee.gain=0;retire()}
 /// Lets go of everything; only once the engine has stopped.
 func empty(){drop();desk.pointee.ring=nil;old=[]}
 private func retire(){
 let now=Date();old.removeAll{now.timeIntervalSince($0.1)>2};if let s=stream{s.cancel();old.append((s,now));stream=nil}
 }
}
