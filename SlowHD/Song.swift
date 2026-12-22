import Foundation
import AVFoundation
extension Config{
 /// What the player uses, the second version as scored.
 static let player:Config={var c=Config();c.patch=3;c.bands[1].noise=false;return c}() // middle band: young tones pass for noise and come out wavering
}
/// One song as the stretcher sees it. Audio is decoded, searched for onsets and measured 8 s at a time, when first needed, and kept.
/// The sections are fixed to the song, so the result does not depend on where playback starts.
final class Song{
 let clip:Clip,cfg:Config
 let size:Int,steps:Int,sections:Int // samples per section, 1024-sample steps per section
 private let given:[Int]?,file:AVAudioFile?,io=NSLock(),memory:Memory?
 private let state=NSCondition()
 private var busy=Set<Int>(),audio=Set<Int>(),found=[Int:[Int]](),wide=[Int:[Float]]()
 private static func layout(_ n:Int,_ hz:Double)->(Int,Int){let s=Int(8*hz)/1024;return (s,n/(s*1024)+1)}
 /// A clip already in memory, optionally with its onsets.
 init(_ clip:Clip,_ cfg:Config,_ given:[Int]?=nil){
 self.clip=clip;self.cfg=cfg;self.given=given;file=nil;memory=nil;(steps,sections)=Song.layout(clip.n,clip.hz);size=steps*1024
 }
 /// A file on disk. Address space is reserved for the whole song, memory is used only for what has been played.
 init?(_ url:URL,_ cfg:Config){
 guard let f=try? AVAudioFile(forReading:url),f.length>0,let m=Memory(Int(f.length)*Int(min(2,f.processingFormat.channelCount))) else{return nil}
 let n=Int(f.length),hz=f.processingFormat.sampleRate,left=Samples(base:UnsafePointer(m.p),count:n,owner:m)
 file=f;memory=m;self.cfg=cfg;given=nil
 clip=Clip(ch:[left,f.processingFormat.channelCount>1 ? Samples(base:UnsafePointer(m.p+n),count:n,owner:m):left],hz:hz)
 (steps,sections)=Song.layout(n,hz);size=steps*1024
 }
 private final class Memory{
 let p:UnsafeMutablePointer<Float>,bytes:Int
 init?(_ n:Int){bytes=n*4;guard let q=mmap(nil,bytes,PROT_READ|PROT_WRITE,MAP_PRIVATE|MAP_ANON,-1,0),q != MAP_FAILED else{return nil};p=q.bindMemory(to:Float.self,capacity:n)}
 deinit{munmap(p,bytes)}
 }
 func section(_ c:Int)->Int{max(0,min(sections-1,c/size))}
 /// Runs the work for one key once, whoever asks first; the others wait for it.
 private func once(_ key:Int,_ done:()->Bool,_ work:()->Void){
 state.lock();while !done(){
 if busy.contains(key){state.wait();continue}
 busy.insert(key);state.unlock();work();state.lock();busy.remove(key);state.broadcast()}
 state.unlock()
 }
 private func load(_ k:Int){
 guard let file,let memory,k>=0,k<sections else{return}
 once(k*8,{audio.contains(k)}){
 io.lock();let a=k*size,n=min(size,clip.n-a),fmt=file.processingFormat;var got=0
 if n>0,let b=AVAudioPCMBuffer(pcmFormat:fmt,frameCapacity:AVAudioFrameCount(n)){
 if file.framePosition != AVAudioFramePosition(a){file.framePosition=AVAudioFramePosition(a)}
 while got<n{b.frameLength=0;guard (try? file.read(into:b,frameCount:AVAudioFrameCount(n-got))) != nil,b.frameLength>0 else{break}
 for c in 0..<Int(min(2,fmt.channelCount)){(memory.p+c*clip.n+a+got).update(from:b.floatChannelData![c],count:Int(b.frameLength))};got+=Int(b.frameLength)}
 }
 io.unlock();state.lock();audio.insert(k);state.unlock()}
 }
 /// Note starts inside section k. Asking also guarantees the audio of the sections next to it.
 func onsets(_ k:Int)->[Int]{
 for q in k-1...k+1{load(q)}
 if let given{return given.filter{$0>=k*size&&$0<(k+1)*size}}
 once(k*8+1,{found[k] != nil}){
 let lo=max(0,k*size-Int(clip.hz)),hi=min(clip.n,(k+1)*size+Int(clip.hz))
 let o=hi-lo<8192 ? []:Onsets.find(Clip(ch:clip.ch.map{$0.part(lo..<hi)},hz:clip.hz),cfg).map{$0+lo}.filter{$0>=k*size&&$0<(k+1)*size}
 state.lock();found[k]=o;state.unlock()}
 state.lock();defer{state.unlock()};return found[k]!
 }
 func widths(_ k:Int,_ band:Int,_ v:Slow,_ f:StereoFFT)->[Float]{
 for q in k-1...k+1{load(q)}
 let key=k*8+2+band
 once(key,{wide[key] != nil}){let w=v.widths(cfg.bands[band],f,k*steps..<min(clip.n/1024+1,(k+1)*steps)).w;state.lock();wide[key]=w;state.unlock()}
 state.lock();defer{state.unlock()};return wide[key]!
 }
 /// Everything needed to start playing at p, worked out side by side.
 func prepare(_ p:Int){
 let a=section(max(0,p-Int(2*clip.hz))),z=min(sections-1,section(p)+1)
 DispatchQueue.concurrentPerform(iterations:z-a+1){_=onsets(a+$0)}
 }
}
