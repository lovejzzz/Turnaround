import SwiftUI
import AVFoundation
import Combine
import UniformTypeIdentifiers

struct DiscAnchor:PreferenceKey{
 static var defaultValue:Anchor<CGRect>?{nil}
 static func reduce(value:inout Anchor<CGRect>?,nextValue:()->Anchor<CGRect>?){value=nextValue() ?? value}
}
/// Asked from other threads whether a song is still the one loaded.
private final class Wanted:@unchecked Sendable{
 private weak var p:Player?;private let id:UUID
 init(_ p:Player,_ id:UUID){self.p=p;self.id=id}
 var still:Bool{Thread.isMainThread ? p?.ticket==id:DispatchQueue.main.sync{p?.ticket==id}}
}
/// What has to follow the song, and only that.
struct Following<Content:View>:View{
 @ObservedObject var head:Head
 @ViewBuilder let content:()->Content
 var body:some View{content()}
}
/// The place in the song, apart from everything else about it.
final class Head:ObservableObject{
 final class Second:ObservableObject{@Published fileprivate(set) var now=0}
 /// One waveform is going over into the next.
 final class Fade:ObservableObject{}
 let second=Second(),fade=Fade()
 /// Told of every step, also while nobody can see the window.
 let moved=PassthroughSubject<Double,Never>()
 /// Whether anything of the window can be seen. If not, the song goes on and nothing is drawn.
 var seen=true{didSet{if seen,!oldValue{objectWillChange.send();fade.objectWillChange.send();count()}}}
 private(set) var at=0.0
 fileprivate func go(_ t:Double){if seen{objectWillChange.send()};at=t;if seen{count()};moved.send(t)}
 private func count(){let s=at.isFinite ? Int(at):0;if s != second.now{second.now=s}}
}
class Player: ObservableObject {
 @Published var marks=[TapeMark]()
 @Published var edit:Cuts?{didSet{if edit==nil{editPast=[];editPick=nil;editGap=nil;slashed=nil;slipping=false;blading=false;editMarks=[]}}} // the whole file is on, with the pieces of the song
 @Published var editPast=[EditStep]() // what Undo goes back to
 @Published var editPick:Int?{didSet{if editPick != nil{editGap=nil}}}
 @Published var editGap:Int? // a grey part instead: the one before this piece
 @Published var slipping=false // T is held
 @Published var blading=false // B: the mouse is a blade and cuts where it clicks
 @Published var slashed:Slash? // the cut that was made last
 @Published var editMarks=[TapeMark]() // all marks, at their places in the file
 var editWhole=0.0
 @Published var editAsking=false
 @Published var closeGaps=true // whether the finished song goes on without what was cut out of it
 @Published var editSaving=false
 @Published var editProblem=""
 private(set) var cuts:Cuts? // the pieces of the file that make up what is loaded
 @Published var file:URL?
 @Published var image:NSImage?
 @Published var problem=""
 @Published var duration=0.0
 @Published var isPlaying=false{didSet{follow()}}
 var discAngle=0.0
 private var rotationTime=ProcessInfo.processInfo.systemUptime
 private var velocity=0.0
 private var settling:Timer?
 private var changeTime=0.0
 private(set) var outgoing=[Float]()
 private(set) var handoff=1.0
 private var reduced:Bool{NSWorkspace.shared.accessibilityDisplayShouldReduceMotion}
 func replaceTrace(_ samples:[Float]){
 guard !samples.isEmpty else{outgoing=[];peaks=[];handoff=1;return}
 outgoing = reduced ? []:peaks
 peaks=samples
 handoff=outgoing.isEmpty ? 1:0
 changeTime=ProcessInfo.processInfo.systemUptime
 if !outgoing.isEmpty{animateWhenPaused()}
 }
 // The turntable coasts independently of the audio transport.
 private func animateWhenPaused(){
 guard !isPlaying,settling==nil,velocity>0 || !outgoing.isEmpty else{return}
 rotationTime=ProcessInfo.processInfo.systemUptime
 let timer=Timer(timeInterval:1/60,repeats:true){[weak self] timer in
 guard let self else{timer.invalidate();return}
 self.advanceMotion()
 self.head.objectWillChange.send()
 if self.isPlaying || (self.velocity==0 && self.outgoing.isEmpty){
 timer.invalidate();self.settling=nil
 }
 }
 settling=timer;RunLoop.main.add(timer,forMode:.common)
 }
 private func advanceMotion(){
 let now=ProcessInfo.processInfo.systemUptime
 let dt=min(0.09,now-rotationTime)
 rotationTime=now
 let target=isPlaying ? 200*Double(pitch.rate):0
 let next=velocity+min(1,dt/(isPlaying ? 0.16:0.20))*(target-velocity)
 velocity = reduced || next<1 ? 0:next
 discAngle=(discAngle+velocity*dt).truncatingRemainder(dividingBy:360*64)
 if !outgoing.isEmpty{
 handoff=reduced ? 1:min(1,(now-changeTime)/0.52)
 if handoff>=1{outgoing=[]}
 if head.seen{head.fade.objectWillChange.send()}
 }
 }
 let engine=AVAudioEngine(), node=AVAudioPlayerNode(), pitch=AVAudioUnitTimePitch()
 private let fader=AVAudioMixerNode() // fades the system unit; its volume glides, a player node's jumps
 var audio:AVAudioFile?
 var temporary:URL?
 @Published var peaks=[Float]()
 /// Where the song is. While it plays that changes forty times a second, and only what shows it is drawn anew: that listens
 /// to `head`. Every other change, by hand or by a key, is told to all who look at the player.
 let head=Head()
 var at:Double{
 get{head.at}
 set{if !beating{objectWillChange.send()};head.go(newValue);follow()}
 }
 private var beating=false
 private func beat(_ t:Double){beating=true;at=t;beating=false}
 @Published var speed=100
 @Published var region:ClosedRange<Double>?
 private var generation=0
 private var anchor=0.0
 private var timer:Timer?
 @Published var zoom=1.0
 @Published var offset=0.0
 func scale(_ factor:Double,_ fraction:Double){
 guard duration>0 else{return}
 let pin=self.pin
 let relative=(pin-offset)*zoom
 let anchor=(0...1).contains(relative) ? relative:fraction
 let focus=offset+anchor/zoom
 zoom=min(64,max(1,zoom*factor))
 offset=max(0,min(1-1/zoom,focus-anchor/zoom))
 }
 @Published var volume=100
 /// The volume stays where it is, only nothing is heard.
 @Published var muted=false{didSet{if muted != oldValue{applyGain()}}}
 private(set) var lastShift=0,lastSpeed=75 // what the keys for the original go back to
 func shiftOnOff(){transpose(semitones==0 ? lastShift:0)}
 func practiceOnOff(){rate(speed==100 ? lastSpeed:100)}
 // What the boards show of the sound. They ask for it only while they are to be seen.
 private(set) lazy var ear=Ear(engine)
 private var listeners=Set<ObjectIdentifier>()
 func hears(_ who:AnyObject,_ yes:Bool){
 let was=listeners.isEmpty
 if yes{listeners.insert(ObjectIdentifier(who))}else if was{return}else{listeners.remove(ObjectIdentifier(who))}
 if yes || was != listeners.isEmpty{ear?.listen(!listeners.isEmpty,hz:engine.outputNode.outputFormat(forBus:0).sampleRate)}
 }
 @Published var semitones=0
 @Published var sourceKey:Int?
 var targetKey:Int?{sourceKey.map{($0+semitones+12)%12}}
 func setTarget(_ key:Int){
 guard let root=sourceKey else{return}
 let delta=(key-root+12)%12
 transpose(delta>6 ? delta-12:delta)
 }
 func transpose(_ steps:Int){
 semitones=max(-12,min(12,steps));if semitones != 0{lastShift=semitones}
 pitch.pitch=studio ? Float(semitones*100):0;if isPlaying{route()}else{readyFine()}
 }
 func setVolume(_ v:Int){
 volume=max(0,min(100,v));if muted{muted=false}else{applyGain()}
 }
 @Published var studio=false
 var activeLoop:ClosedRange<Double>?{studio ? region:nil}
 func mode(_ full:Bool){
 guard full != studio else{return}
 // Only the loop boundary changes the scheduled audio segments.
 let reschedule=isPlaying && region != nil
 holding=false
 if reschedule{tick()}
 studio=full
 pitch.rate=full ? Float(speed)/100:1
 pitch.pitch=full ? Float(semitones*100):0
 if reschedule{begin()}else if isPlaying{route()}else{readyFine()}
 }
 func rate(_ n:Int){
 speed=min(200,max(10,n));if speed != 100{lastSpeed=speed};pitch.rate=studio ? Float(speed)/100:1
 if isPlaying{route()}else{readyFine()}
 }
 /// The next step of 5 (`fine`: 1) percent.
 func nudge(_ up:Bool,fine:Bool){
 let step=fine ? 1:5
 rate((up ? speed/step+1:(speed+step-1)/step-1)*step)
 }
 /// Nothing is being practised, so another song may take its place unasked.
 /// A song brought back at start-up and not played since does not count; neither does one that has played to its end.
 var idle:Bool{file==nil || !used || (!isPlaying && region==nil && at==0 && scratchPhase==nil)}
 private var used=false // played since it was loaded
 private var stopped=0.0 // when the engine last stopped
 func halt(){
 // an arrow key held down stops and starts faster than a fade is worth waiting for
 if engine.isRunning,!engine.isInManualRenderingMode,ProcessInfo.processInfo.systemUptime-stopped>0.06{live?.hush()}
 defer{stopped=ProcessInfo.processInfo.systemUptime}
 scratchPhase=nil;scratchReader=nil;holding=false
 generation+=1;timer?.invalidate();timer=nil
 next?.cancel();next=nil
 node.stop();pitch.reset();isPlaying=false;animateWhenPaused() // left without input for a while, the unit stops asking for any
 if engine.isRunning{engine.pause()}
 for v in voices{v.drop()}
 live=nil;onNode=false;fineLive=false
 fader.outputVolume=1;applyGain()
 }
 // Every song keeps its own place, speed, loop, zoom and key: [at, speed, loop from, loop to, zoom, offset, semitones, key].
 static func practiceKey(_ url:URL)->String{"practice."+url.path}
 private var kept=[Double]()
 /// Writes down where practice stands, if anything changed. Called every few seconds, so that a crash costs next to nothing.
 func remember(){
 guard let file,duration>0,!holding,edit==nil else{return}
 let from:Double=region?.lowerBound ?? -1,to:Double=region?.upperBound ?? -1,key=Double(sourceKey ?? -1)
 let now:[Double]=[at,Double(speed),from,to,zoom,offset,Double(semitones),key,Double(volume)]
 guard now != kept else{return}
 kept=now
 let d=UserDefaults.standard
 d.set(volume,forKey:"gainPercent");d.set(file.path,forKey:"practiceFile")
 d.set(Array(now.dropLast()),forKey:Player.practiceKey(file))
 }
 private func recall(fromStart:Bool){
 kept=[]
 guard let file,let s=UserDefaults.standard.array(forKey:Player.practiceKey(file)) as? [Double],s.count==8 else{rate(100);return}
 if (0..<12).contains(Int(s[7])){sourceKey=Int(s[7])}
 transpose(Int(s[6]));at=max(0,min(duration,s[0]));rate(Int(s[1]))
 if s[2]>=0 && s[3]>s[2] && s[3]<=duration{region=s[2]...s[3]}
 zoom=min(64,max(1,s[4]));offset=max(0,min(1-1/zoom,s[5]))
 if fromStart{at=0;offset=0}
 placed=false;roaming=false
 }
 /// Up to 1.48 there was a single record, for the last song only.
 private static func adoptOldRecord(){
 let d=UserDefaults.standard
 guard let old=d.array(forKey:"practiceState") as? [Double],old.count==6,let path=d.string(forKey:"practiceFile") else{return}
 let key=practiceKey(URL(fileURLWithPath:path))
 if d.object(forKey:key)==nil{d.set(old+[Double(d.integer(forKey:"practiceSteps")),Double(d.object(forKey:"practiceRoot") as? Int ?? -1)],forKey:key)}
 for k in ["practiceState","practiceSteps","practiceRoot","gainMuted"]{d.removeObject(forKey:k)}
 }
 /// What is left to do once the sound stops: the song was taken out of the library while it was playing.
 var parting:(()->Void)?
 /// The song came to its end by itself, and nothing of it is being practised.
 var finished:(()->Void)?
 private func over(){
 at=0;placed=false
 let on=parting==nil && activeLoop==nil && edit==nil && !holding
 part();if on{DispatchQueue.main.async{[weak self] in if let self,!self.isPlaying{self.finished?()}}}
 }
 private func part(){DispatchQueue.main.async{[weak self] in if let self,!self.isPlaying,let last=self.parting{self.parting=nil;last()}}}
 func dispose(){
 parting=nil;remember();halt();engine.stop();audio=nil;song=nil;standby?.cancel();standby=nil;for v in voices{v.empty()}
 if let temp=temporary{try? fm.removeItem(at:temp);temporary=nil}
 film?.close();film=nil
 }
 /// The song is gone, so nothing is loaded any more. What was practised stays on record, in case it comes back.
 func unload(){
 dispose();ticket=UUID();trackChanged.send(ticket)
 file=nil;edit=nil;editAsking=false;cuts=nil;kept=[];image=nil;artworkTicket=nil;hasFilm=false;problem="";marks=[];replaceTrace([])
 used=false;placed=false;roaming=false;replayPoint=0;duration=0;at=0;region=nil;sourceKey=nil;transpose(0);rate(100);zoom=1;offset=0
 }
 func zoomAtPin(_ factor:Double){
 guard duration>0 else{return}
 let pin=self.pin
 let relative=(pin-offset)*zoom
 let fraction=(0...1).contains(relative) ? relative:0.5
 roaming=false
 withAnimation(reduced ? nil:.timingCurve(0.22,0.70,0.26,1,duration:0.24)){
 zoom=min(64,max(1,zoom*factor))
 offset=max(0,min(1-1/zoom,pin-fraction/zoom))
 }
 }
 @Published var loopSeconds=Double(UserDefaults.standard.integer(forKey:"loopSeconds")>0 ? UserDefaults.standard.integer(forKey:"loopSeconds"):5)
 @Published var trialSeconds:Double?
 var shownRange:ClosedRange<Double>?{
 guard let r=activeLoop else{return nil}
 if let t=trialSeconds{return r.lowerBound...min(duration,r.lowerBound+t)}
 return r
 }
 var currentLength:Double{if let r=shownRange{return r.upperBound-r.lowerBound};return trialSeconds ?? loopSeconds}
 var secondsText:String{
 let n=currentLength
 return String(format:abs(n-n.rounded())<0.05 ? "%.0fs":"%.1fs",n)
 }
 func setSeconds(_ seconds:Double){
 trialSeconds=nil
 loopSeconds=max(1,seconds.rounded())
 UserDefaults.standard.set(Int(loopSeconds),forKey:"loopSeconds")
 if let r=activeLoop{
 let end=min(duration,r.lowerBound+loopSeconds)
 revealRange(r.lowerBound,end)
 resize(r.lowerBound...end)
 }
 }
 /// Moves the edges of the loop. A pin that was inside stays inside.
 func resize(_ r:ClosedRange<Double>){
 let inside=region?.contains(at)==true
 let byHand=placed
 region=r;seek(inside && at>=r.upperBound ? r.lowerBound:at);placed=byHand
 }
 func toggleLoop(){
 guard studio,duration>0,edit==nil else{return}
 if region != nil{clearLoop();return}
 if isPlaying{tick()}
 let start=at
 guard duration-start>=0.1 else{return}
 let end=min(duration,start+loopSeconds)
 revealRange(start,end)
 loop(start,end)
 }
 func revealRange(_ start:Double,_ end:Double){
 if (end-start)*zoom>duration*0.88{zoom=max(1,duration*0.88/(end-start))}
 if start/duration<offset || end/duration>offset+1/zoom{
 offset=max(0,min(1-1/zoom,start/duration-0.06/zoom))
 }
 }
 /// Brings the pin into the picture if it is outside.
 private func show(){
 if duration>0 && (pin<offset || pin>offset+1/zoom){offset=max(0,min(1-1/zoom,pin-0.5/zoom))}
 }
 /// The waveform was pushed away from the pin by hand, so it does not run after the pin until that is back in the picture.
 private var roaming=false
 /// Moves the waveform sideways by a part of its width.
 func pan(_ part:Double){
 guard duration>0,zoom>1 else{return}
 offset=max(0,min(1-1/zoom,offset+part/zoom))
 roaming=pin<offset || pin>offset+1/zoom
 }
 /// Plays a stretch and leaves the pin at a place in it.
 private var trial:(end:Double,rest:Double)?
 func listen(_ from:Double,_ to:Double,then rest:Double){
 seek(from);if !isPlaying{begin()}
 if isPlaying{trial=(to,rest)}else{at=rest}
 }
 func seek(_ t:Double){
 trial=nil
 let resume=isPlaying;halt()
 at=max(0,min(t,duration));placed=true;roaming=false
 show()
 if resume{begin()}else{readyFine()}
 }
 func loop(_ a:Double,_ b:Double){
 let lo=max(0,min(a,b)),hi=min(duration,max(a,b))
 if hi-lo<0.1{return}
 region=lo...hi;seek(lo);placed=false
 }
 func clearLoop(){region=nil;seek(at)}
 /// While the pin is dragged it shows where it will land; the sound goes on until it is let go.
 private(set) var holding=false
 func hold(_ t:Double){holding=isPlaying;at=max(0,min(t,duration))}
 var typing=false // the search field has the keyboard
 @Published var spaceDown=false
 private(set) var replayPoint=0.0
 /// The pin stands where it was put by hand. Once the sound has been inside the loop that no longer counts.
 private var placed=false
 /// Where play begins: with a loop at its start, unless the pin was put somewhere else.
 var startPoint:Double{
 if !placed,let r=activeLoop{return r.lowerBound}
 return at>=duration-0.00005 ? 0:at
 }
 func toggle(){
 trial=nil
 if isPlaying{tick();halt();readyFine();part()}
 else{
 replayPoint=startPoint;roaming=false
 if at != replayPoint{at=replayPoint;show()}
 begin()
 }
 }
 func replay(){
 guard audio != nil,duration>0,scratchPhase==nil else{return}
 seek(replayPoint)
 if !isPlaying{begin()}
 }
 private var scratchPhase:Double?
 private var resumeDisc=false
 private var grainTime=0.0
 private var turnTime=0.0
 private var scratchReader:AVAudioFile?
 // Read a short window independently of the scheduled track, then resample it
 // in the direction of the hand. Ramp both ends to avoid clicks at rest.
 static func grain(_ f:AVAudioFile,at time:Double,velocity:Double)->AVAudioPCMBuffer?{
 let fmt=f.processingFormat,hz=fmt.sampleRate
 let rate=max(0.28,min(3.0,abs(velocity)))
 let count=Int(hz*0.046)
 let length=Int(Double(count)*rate)+2
 let center=Int64(max(0,time)*hz)
 let first=max(0,center-Int64(length/2))
 guard first<f.length,let input=AVAudioPCMBuffer(pcmFormat:fmt,frameCapacity:AVAudioFrameCount(length)),
 let output=AVAudioPCMBuffer(pcmFormat:fmt,frameCapacity:AVAudioFrameCount(count)) else{return nil}
 f.framePosition=first
 do{try f.read(into:input)}catch{return nil}
 guard let src=input.floatChannelData,let dst=output.floatChannelData,input.frameLength>1 else{return nil}
 let n=min(count,Int(Double(input.frameLength-1)/rate))
 guard n>1 else{return nil}
 output.frameLength=AVAudioFrameCount(n)
 for j in 0..<n{
 let phase=Double(velocity<0 ? n-1-j:j)*rate
 let k=Int(phase),mix=Float(phase-Double(k))
 let gain=Float(min(1,Double(min(j,n-1-j))/(hz*0.004)))
 for channel in 0..<Int(fmt.channelCount){
 let samples=src[channel]
 dst[channel][j]=(samples[k]*(1-mix)+samples[k+1]*mix)*gain
 }
 }
 return output
 }
 func scratch(_ point:CGPoint,side:CGFloat,ended:Bool){
 guard let f=audio,duration>0 else{return}
 let x=point.x-side/2,y=point.y-side/2
 let a=atan2(y,x)
 if scratchPhase==nil{
 guard !ended,hypot(x,y)>4 else{return}
 resumeDisc=isPlaying
 if isPlaying{tick()}
 halt();settling?.invalidate();settling=nil;velocity=0
 scratchPhase=a;turnTime=ProcessInfo.processInfo.systemUptime;grainTime=turnTime-0.05
 scratchReader=try? AVAudioFile(forReading:f.url)
 if scratchReader != nil{try? engine.start()}
 }
 if let previous=scratchPhase,hypot(x,y)>4{
 let delta=atan2(sin(a-previous),cos(a-previous))
 scratchPhase=a
 discAngle+=delta*180/Double.pi
 let seconds=delta*1.8/(2*Double.pi)
 at=min(duration,max(0,at+seconds));placed=true;roaming=false
 if zoom>1{show()}
 let now=ProcessInfo.processInfo.systemUptime
 let elapsed=max(0.003,now-turnTime);turnTime=now
 if !ended,abs(seconds)>0.0001,now-grainTime>=0.043,engine.isRunning,let reader=scratchReader,
 !quiet,let buffer=Self.grain(reader,at:edit?.file(at) ?? at,velocity:seconds/elapsed){
 grainTime=now;node.scheduleBuffer(buffer,at:nil,options:.interrupts)
 if !node.isPlaying{node.play()}
 }
 }
 if ended{
 let resume=resumeDisc
 halt()
 if resume{begin()}
 }
 }
 // MARK: two ways to play slowly
 // Up to 40 % speed the sound can come from SlowHD, rendered ahead of time by a thread of its own. Everything else, and every
 // moment in which SlowHD is not ready, comes from the system's time-pitch unit. route() compares what should be playing with
 // what is, and may be called at any time.
 static let fineTop=40
 @Published private(set) var fineLive=false
 var fineSuits:Bool{edit==nil && studio && speed<=Player.fineTop && song != nil}
 private func fits(_ k:SlowStream.Key)->Bool{k.rate==Double(speed)/100 && k.steps==semitones}
 private var song:Song?
 private let voices=[SlowVoice(),SlowVoice()]
 private var live:SlowVoice?           // heard now, unless the system unit is
 private var onNode=false              // the system unit is heard
 private var standby:SlowStream?,waiting=0 // rendered ahead while paused
 private var next:SlowStream?,need=0.0,due=0.0,asked=0.0
 private var strikes=0                 // times SlowHD could not keep up since playing began
 var drag=0.0{didSet{live?.stream?.drag=drag;next?.drag=drag}} // tests: pretend the computer is this slow (seconds per second of sound)
 var fineTrying:Bool{next != nil}
 var fineGaps:Int{voices.reduce(0){$0+$1.gaps}}
 // Only the offline comparison harness can bypass Slow HD.
 #if SLOW_HD_TEST
 private var fine=true
 func toggleFine(){
 fine.toggle();strikes=0
 if isPlaying{route()}else{readyFine()}
 }
 #else
 private let fine=true
 #endif
 private var useFine:Bool{fine && fineSuits && strikes<3}
 /// While nothing is playing, renders the first seconds from the pin, so that pressing play is answered at once.
 private func readyFine(){
 waiting+=1;let id=waiting
 DispatchQueue.main.asyncAfter(deadline:.now()+0.12){[weak self] in // not for every step of a drag
 guard let self,id==self.waiting,!self.isPlaying,self.scratchPhase==nil,self.startPoint<self.duration-0.05 else{return}
 guard self.useFine,let song=self.song,let key=self.fineKey(self.startPoint) else{self.standby?.cancel();self.standby=nil;return}
 if self.standby?.key != key{self.standby?.cancel();self.standby=SlowStream(song,key,drag:self.drag)}
 }
 }
 private func fineKey(_ from:Double)->SlowStream.Key?{
 guard let song else{return nil}
 let hz=song.clip.hz,r=activeLoop.flatMap{from<$0.upperBound ? $0:nil}
 let lo=Int((r?.lowerBound ?? 0)*hz),hi=min(song.clip.n,Int(((r?.upperBound ?? duration)*hz).rounded()))
 return .init(from:max(0,min(hi-1,Int(from*hz))),rate:Double(speed)/100,steps:semitones,lo:lo,hi:hi,loops:r != nil)
 }
 private var gain:Float{muted ? 0:Float(volume)/100}
 private func applyGain(){for v in voices{v.node.volume=gain};node.volume=gain}
 private func fadeNode(in up:Bool){
 let id=generation
 for i in 0...4{DispatchQueue.main.asyncAfter(deadline:.now()+Double(i)*0.01){[weak self] in
 guard let self,id==self.generation else{return}
 if i<4{self.fader.outputVolume=Float(up ? i:2-min(2,i))/Float(up ? 3:2)}
 if i==4 && !up{self.node.stop()}
 }}
 }
 private func startNode(_ start:Double,soft:Bool){
 guard let f=audio else{return}
 generation+=1;node.stop()
 pitch.reset()
 let active=activeLoop.flatMap{start<$0.upperBound ? $0:nil}
 let end=active?.upperBound ?? duration
 anchor=start
 let id=generation,hz=f.processingFormat.sampleRate
 if let edit{ // straight from the file, piece by piece
 let steps=edit.steps(f,from:AVAudioFramePosition((start*hz).rounded()),tape:editWhole)
 for (i,step) in steps.enumerated(){
 let done:AVAudioPlayerNodeCompletionHandler?=i<steps.count-1 ? nil:{[weak self] _ in DispatchQueue.main.async{
 guard let self,id==self.generation else{return}
 let rest=self.trial?.rest;self.trial=nil;self.halt();self.at=rest ?? 0;self.placed=false;self.part()
 }}
 switch step{
 case .part(let from,let count):node.scheduleSegment(f,startingFrame:from,frameCount:count,at:nil,completionCallbackType:.dataPlayedBack,completionHandler:done)
 case .mix(let b):node.scheduleBuffer(b,at:nil,options:[],completionCallbackType:.dataPlayedBack,completionHandler:done)
 }
 }
 fader.outputVolume=soft ? 0:1;if soft{fadeNode(in:true)}
 node.play();onNode=true
 return
 }
 func enqueue(_ start:Double){
 guard id==generation else{return}
 let first=AVAudioFramePosition(start*hz)
 let frames=AVAudioFrameCount(max(1,min(f.length,AVAudioFramePosition((end*hz).rounded()))-first))
 node.scheduleSegment(f,startingFrame:first,frameCount:frames,at:nil,completionCallbackType:active == nil ? .dataPlayedBack:.dataConsumed){[weak self] _ in
 DispatchQueue.main.async{
 guard let self=self,id==self.generation else{return}
 if let r=active{enqueue(r.lowerBound)}else{self.halt();self.over()}
 }
 }
 }
 enqueue(anchor)
 if let r=active{enqueue(r.lowerBound)}
 fader.outputVolume=soft ? 0:1;if soft{fadeNode(in:true)}
 node.play();onNode=true
 }
 /// The system unit's clock runs ahead of its sound; `early` takes that off (measured at 10, 20 and 40 % speed).
 private func nodeTime(early:Double=0)->Double?{
 guard onNode,let rt=node.lastRenderTime,rt.isSampleTimeValid || rt.isHostTimeValid,let t=node.playerTime(forNodeTime:rt) else{return nil}
 let pos=max(anchor,anchor+Double(t.sampleTime)/t.sampleRate-early)
 if let r=activeLoop,anchor<r.upperBound,pos>=r.upperBound{return r.lowerBound+(pos-r.lowerBound).truncatingRemainder(dividingBy:r.upperBound-r.lowerBound)}
 return min(duration,pos)
 }
 /// The moment of the song being heard.
 private func heard()->Double{
 if let s=live?.stream{return min(duration,s.position)}
 return onNode ? nodeTime(early:0.036+0.05*Double(pitch.rate)) ?? anchor:at
 }
 // MARK: the picture of a video
 @Published private(set) var film:Film?
 @Published private(set) var hasFilm=false // known before the picture is ready
 /// The moment that will be heard in s seconds. The sound card needs a while, wireless headphones a long while.
 private func later(_ s:Double)->Double{
 let from=heard(),t=from+(s-engine.outputNode.presentationLatency)*Double(pitch.rate)
 if let r=activeLoop,from<r.upperBound,t>=r.upperBound{return r.lowerBound+(t-r.lowerBound).truncatingRemainder(dividingBy:r.upperBound-r.lowerBound)}
 return max(0,min(duration,t))
 }
 private func filmed(_ s:Double)->Double{inFile(later(s))}
 private func inFile(_ t:Double)->Double{edit?.file(t) ?? cuts?.source(t) ?? t}
 private var sounding:Bool{isPlaying && !holding && scratchPhase==nil && (live != nil || onNode)}
 /// Called whenever the pin moves or playing begins or ends.
 private func follow(){
 guard let film else{return}
 if sounding{film.run(Double(pitch.rate)){[weak self] in self?.filmed($0) ?? 0}}
 else if !isPlaying || holding || scratchPhase != nil{film.rest(inFile(at),loose:holding || scratchPhase != nil)}
 }
 private func project(_ new:Film){
 film=new
 new.landed={[weak self,weak new] rate,aim,due in
 guard let self,let new,self.film===new else{return}
 if self.sounding,Double(self.pitch.rate)==rate{new.start(rate,aim,due){self.filmed($0)}}else{self.follow()}
 }
 follow()
 }
 /// Has SlowHD start rendering, from the moment that will be heard `lead` seconds from now.
 private func request(need:Double,lead:Double=0){
 guard let song else{return}
 next?.cancel();next=nil
 let now=heard();var from=now+lead*Double(speed)/100
 if let r=activeLoop,now<r.upperBound{if from>=r.upperBound{from=r.lowerBound+(from-r.lowerBound).truncatingRemainder(dividingBy:r.upperBound-r.lowerBound)}}
 else if lead>0,from>=duration-0.05{return}
 guard let key=fineKey(from) else{return}
 self.need=need;asked=ProcessInfo.processInfo.systemUptime;due=asked+(lead>0 ? lead+0.03:0)
 if let s=standby,s.key==key{standby=nil;next=s;handOver();return}
 standby?.cancel();standby=nil
 next=SlowStream(song,key,need:need,drag:drag){[weak self] in self?.handOver()}
 }
 /// Puts the waiting stream on once enough of it is ready.
 private func handOver(){
 guard isPlaying,let s=next else{return}
 let now=ProcessInfo.processInfo.systemUptime,silent=live==nil && !onNode
 guard now>=due else{return}
 let pos=silent ? at:heard(),have=s.ahead(pos)
 if have>=need || (s.complete && have>0),let v=voices.first(where:{$0.idle}){
 next=nil;s.skip(to:pos)
 if let old=live{if let o=old.stream{s.align(with:o)};old.close()}
 if onNode{generation+=1;onNode=false;fadeNode(in:false)}
 v.play(s,fade:silent ? 0.002:0.03);live=v;fineLive=true
 }else if silent{
 if now-asked>0.22{startNode(at,soft:false);need=1.5} // taking too long: begin with the system unit
 }else if s.complete || now>(due>asked ? due+1:asked+6){ // too late or still too slow
 next=nil;s.cancel();if !s.complete{strikes+=1}
 }else{s.skip(to:pos)}
 }
 private func route(){
 guard isPlaying else{return}
 if useFine{
 if let s=live?.stream,fits(s.key){if let n=next,!fits(n.key){n.cancel();next=nil}}
 else if let n=next{if !fits(n.key),ProcessInfo.processInfo.systemUptime-asked>0.3{request(need:0.12)}} // while the knob turns, finish what was begun
 else if onNode && strikes>0{request(need:2,lead:4)}
 else{request(need:0.12)}
 }else{
 next?.cancel();next=nil
 if !onNode{let pos=heard(),was=live != nil;live?.close();live=nil;fineLive=false;startNode(pos,soft:was)}
 }
 }
 /// Headphones in or out: the system has stopped the engine. Connect to the new device and carry on from the same place.
 private func deviceChanged(){
 guard !engine.isRunning else{return}
 let playing=isPlaying
 if playing{halt()}
 engine.connect(engine.mainMixerNode,to:engine.outputNode,format:nil)
 if playing{resume(6)}
 }
 private func resume(_ tries:Int){
 begin()
 guard !isPlaying,tries>0 else{return}
 let id=ticket,pin=at
 DispatchQueue.main.asyncAfter(deadline:.now()+0.25){[weak self] in // a new device may need a moment
 guard let self,id==self.ticket,!self.isPlaying,self.at==pin else{return}
 self.resume(tries-1)
 }
 }
 func begin(){
 guard audio != nil,duration>0 else{return}
 halt()
 if at>=duration-0.00005{at=0}
 do{try engine.start()}catch{problem="Audio device unavailable";return}
 if !problem.isEmpty{problem=""}
 settling?.invalidate();settling=nil
 rotationTime=ProcessInfo.processInfo.systemUptime
 strikes=0;isPlaying=true;used=true
 if useFine{fader.outputVolume=0} // its volume glides, so it must be down before it is needed
 route()
 let t=Timer(timeInterval:1/40,repeats:true){[weak self] _ in self?.tick()}
 RunLoop.main.add(t,forMode:.common);timer=t
 }
 /// The window is on its way between small and full screen: play on, but do not make it draw.
 var unseen=false
 func tick(){
 guard isPlaying else{return}
 if onNode{guard let t=nodeTime() else{return};if !holding && !unseen{beat(t)}}
 else if let s=live?.stream{
 let pos=min(duration,s.position)
 if !holding && !unseen{beat(pos)}
 if s.finished{halt();over();return}
 // Running low: let the system unit take over before the sound stops, and try again further on.
 if !s.complete,s.buffered<(s.deep ? 0.2:0.06){
 strikes+=1;next?.cancel();next=nil
 live?.close();live=nil;fineLive=false;startNode(pos,soft:true)
 }
 }
 if let t=trial,!holding,at>=t.end{trial=nil;halt();at=t.rest;show();return}
 if unseen{follow()}else{advanceMotion()}
 handOver();route()
 if placed,!holding,let r=activeLoop,at>=r.lowerBound,at<r.upperBound{placed=false}
 let hidden=zoom>1 && duration>0 && (pin<offset || pin>offset+1/zoom)
 if !hidden{roaming=false}
 if hidden && !holding && !roaming{offset=min(1-1/zoom,max(0,pin-0.1/zoom))}
 }
 private final class Trace {
 let samples:[Float]
 init(_ samples:[Float]){self.samples=samples}
 }
 private static let traces:NSCache<NSString,Trace>={
 let c=NSCache<NSString,Trace>();c.totalCostLimit=32*1024*1024;c.countLimit=128;return c
 }()
 private static let prep=DispatchQueue(label:"Turnaround.waveform",qos:.utility)
 private static func traceID(_ url:URL,_ cuts:Cuts?=nil)->NSString{
 let info=try? url.resourceValues(forKeys:[.fileSizeKey,.contentModificationDateKey])
 let size=info?.fileSize ?? 0,date=info?.contentModificationDate?.timeIntervalSince1970 ?? 0
 return "\(url.path)#\(size)#\(date)#\(cuts.map{$0.pieces.map{"\($0.from)-\($0.to)"+($0.still ? "s":"")}.joined(separator:",")} ?? "")" as NSString
 }
 static func warm(_ urls:[URL]){
 prep.async{
 for url in urls.prefix(8){
 let key=traceID(url)
 if traces.object(forKey:key) != nil{continue}
 let samples=waveform(url)
 if !samples.isEmpty{traces.setObject(Trace(samples),forKey:key,cost:samples.count*4)}
 }
 }
 }
 static func waveform(_ url:URL)->[Float]{
 guard let file=try? AVAudioFile(forReading:url),file.length>0,
 let buf=AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:16384) else{return []}
 let n=65536
 var out=[Float](repeating:0,count:n),heard=out,base=0
 let length=Int(file.length)
 while base<length{
 do{try file.read(into:buf)}catch{break}
 guard buf.frameLength>0,let channels=buf.floatChannelData else{break}
 for c in 0..<Int(buf.format.channelCount){
 let samples=channels[c]
 for i in 0..<Int(buf.frameLength){
 let k=min(n-1,(base+i)*n/length)
 out[k]+=samples[i]*samples[i];heard[k]+=1
 }
 }
 base+=Int(buf.frameLength)
 }
 // How loud it is, not how high the peaks are: in many recordings every peak touches the ceiling, and they would draw one solid block.
 for k in 0..<n{out[k]=heard[k]>0 ? sqrt(out[k]/heard[k]):0}
 let top=max(0.000001,stride(from:0,to:n,by:8).map{level(out,$0,$0+8)}.max() ?? 1)
 let blocks=stride(from:0,to:n,by:32).map{level(out,$0,$0+32)/top}.filter{$0>0.01}.sorted()
 // the curve fits the song: half of it is higher than half the height, soft songs and loud ones alike
 let middle=Double(blocks.isEmpty ? 0.5:blocks[blocks.count/2])
 let curve=Float(min(1.6,max(0.5,log(0.5)/log(min(0.95,middle)))))
 return out.map{let v=pow($0/top,curve);return v/pow(1+pow(v,8),0.125)} // rounded off below the edge
 }
 /// The height of one bar that stands for several samples of the waveform.
 static func level(_ samples:[Float],_ from:Int,_ to:Int)->Float{
 guard to>from else{return 0}
 var sum:Float=0
 for k in from..<to{sum+=samples[k]*samples[k]}
 return sqrt(sum/Float(to-from))
 }

 var ticket=UUID()
 let trackChanged=PassthroughSubject<UUID,Never>()
 let artworkReady=PassthroughSubject<UUID,Never>()
 private(set) var artworkTicket:UUID?
 init(){
 engine.attach(node);engine.attach(pitch);engine.attach(fader);for v in voices{engine.attach(v.node)}
 let settings=UserDefaults.standard
 if let v=settings.object(forKey:"gainPercent") as? Int{setVolume(v)}
 NotificationCenter.default.addObserver(forName:.AVAudioEngineConfigurationChange,object:engine,queue:nil){[weak self] _ in DispatchQueue.main.async{self?.deviceChanged()}} // never wait for the main thread here
 let t=Timer(timeInterval:3,repeats:true){[weak self] _ in self?.remember()};t.tolerance=1
 RunLoop.main.add(t,forMode:.common)
 Player.adoptOldRecord()
 if let path=settings.string(forKey:"practiceFile"),Library.isOut(URL(fileURLWithPath:path)){} // taken out of the library: start with nothing
 else if let path=settings.string(forKey:"practiceFile"),Player.accepts(URL(fileURLWithPath:path)){loadFile(URL(fileURLWithPath:path),autoplay:false)}
 else if let name=settings.string(forKey:"recent"){
 if name.contains("/"){load(name)}
 else if let groups=try? fm.contentsOfDirectory(at:homeFolder,includingPropertiesForKeys:nil,options:.skipsHiddenFiles){
 for group in groups where fm.fileExists(atPath:group.appendingPathComponent(name).path){
 load(group.lastPathComponent+"/"+name);break
 }
 }
 }
 }
 func load(_ name:String,autoplay:Bool=false,fromStart:Bool=false){
 let url=Places.file(name).standardizedFileURL.resolvingSymlinksInPath()
 guard Places.holds(url), fm.fileExists(atPath:url.path) else{return}
 loadFile(url,autoplay:autoplay,fromStart:fromStart,recent:name)
 }
 static func still(_ url:URL)->Data{
 let p=Process(),pipe=Pipe()
 p.executableURL=runtime;p.arguments=["-I",Bundle.main.path(forResource:"library",ofType:"py")!,"--still",url.path]
 p.standardOutput=pipe;p.standardError=FileHandle.nullDevice
 do{try p.run()}catch{return Data()}
 let data=pipe.fileHandleForReading.readDataToEndOfFile();p.waitUntilExit();return data
 }
 static let formats="mp3 wav wave aif aiff aifc flac m4a m4b aac alac ogg oga opus weba webm caf au snd wma ape wv ac3 eac3 dts dsf dff amr mka mp2 mp4 mov m4v mkv 3gp tak tta mpga mpc speex spx".split(separator:" ")
 static func accepts(_ url:URL)->Bool{
 guard url.isFileURL, (try? url.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile)==true else{return false}
 return formats.contains(Substring(url.pathExtension.lowercased())) || (try? url.resourceValues(forKeys:[.contentTypeKey]).contentType?.conforms(to:.audio))==true
 }
 /// `fromStart`: play from the beginning, with the speed, loop, key and zoom the song had.
 func loadFile(_ url:URL,autoplay:Bool=true,fromStart:Bool=false,recent:String?=nil,whole:Bool=false,again:Bool=false){
 guard recent != nil || Player.accepts(url) else{return}
 parting=nil // asked for again
 if file==url && audio != nil && !whole && !again{
 if autoplay && !isPlaying{if fromStart{replayPoint=0;replay()}else{toggle()}}
 return
 }
 if !again{leaveEdit()} // before the pieces are looked up: it may be the same song
 let kept=whole ? nil:Edit.of(url)
 dispose();edit=nil;editAsking=false;cuts=nil;trial=nil;used=false;placed=false;roaming=false;replayPoint=0;zoom=1;offset=0;duration=0;at=0;region=nil;sourceKey=nil;transpose(0)
 let key=Player.traceID(url,kept)
 let hit=Player.traces.object(forKey:key)
 if let hit{replaceTrace(hit.samples)}
 file=url;if whole{marks=[]}else{readMarks()};problem=""
 if let recent{UserDefaults.standard.set(recent,forKey:"recent")}
 let token=UUID();ticket=token;trackChanged.send(token)
 let mayFilm=Film.formats.contains(url.pathExtension.lowercased())
 if mayFilm{
 DispatchQueue.global(qos:.userInitiated).async{
 let moving=Film.has(url)
 DispatchQueue.main.async{if token==self.ticket{self.hasFilm=moving}}
 guard moving else{return}
 let wanted=Wanted(self,token)
 Task.detached(priority:.userInitiated){
 let film=await Film.open(url,wanted:{wanted.still})
 await MainActor.run{if let film{if token==self.ticket{self.project(film)}else{film.close()}}}
 }
 }
 }else{hasFilm=false}
 DispatchQueue.global(qos:.userInitiated).async{
 func extract(_ args:[String])->Data{
 let p=Process(),pipe=Pipe()
 p.executableURL=tool("ffmpeg")
 p.arguments=["-nostdin","-v","error","-protocol_whitelist","file,pipe","-i",url.path]+args+["pipe:1"]
 p.standardOutput=pipe;p.standardError=FileHandle.nullDevice
 do{try p.run()}catch{return Data()}
 let data=pipe.fileHandleForReading.readDataToEndOfFile();p.waitUntilExit();return data
 }
 DispatchQueue.global(qos:.userInitiated).async{
 // a video is best shown by a frame from inside it: the same one as in the library
 let bytes=mayFilm ? Player.still(url):extract(["-map","0:v:0","-frames:v","1","-vf","scale=480:-1","-f","image2pipe","-c:v","png"])
 DispatchQueue.main.async{if token==self.ticket{self.image=NSImage(data:bytes);self.artworkTicket=token;self.artworkReady.send(token)}}
 }
 var src=url
 var af=try? AVAudioFile(forReading:url)
 if af==nil || af?.length==0 || (af?.processingFormat.channelCount ?? 0)>2 {
 af=nil
 src=fm.temporaryDirectory.appendingPathComponent("Turnaround-"+UUID().uuidString+".caf")
 let p=Process()
 p.executableURL=tool("ffmpeg")
 p.arguments=["-nostdin","-v","error","-protocol_whitelist","file,pipe","-i",url.path,"-map","0:a:0","-vn","-ac","2","-c:a","pcm_f32le",src.path]
 do{try p.run();p.waitUntilExit();if p.terminationStatus==0{af=try? AVAudioFile(forReading:src)}}catch{}
 }
 var made:Cuts?
 if let kept,let entire=af,entire.length>0,let short=kept.render(entire),let opened=try? AVAudioFile(forReading:short){
 if src != url{try? fm.removeItem(at:src)}
 src=short;af=opened;made=kept
 }
 let input=src,decoded=af,parts=made
 let hz=af?.processingFormat.sampleRate ?? 0,slow=hz==44100 || hz==48000 ? Song(src,.player):nil // the rates it was tuned at
 DispatchQueue.main.async{
 guard token==self.ticket,let f=decoded,f.length>0 else{
 if input != url{try? fm.removeItem(at:input)}
 if token==self.ticket{self.peaks=[];self.outgoing=[];self.handoff=1;self.problem="Can’t play this file"};return
 }
 if input != url{self.temporary=input}
 self.audio=f;self.cuts=parts;self.duration=Double(f.length)/f.processingFormat.sampleRate
 self.engine.connect(self.node,to:self.pitch,format:f.processingFormat)
 self.engine.connect(self.pitch,to:self.fader,format:f.processingFormat)
 self.engine.connect(self.fader,to:self.engine.mainMixerNode,format:f.processingFormat)
 self.song=slow
 if let stereo=AVAudioFormat(standardFormatWithSampleRate:f.processingFormat.sampleRate,channels:2){for v in self.voices{self.engine.connect(v.node,to:self.engine.mainMixerNode,format:stereo)}}
 if whole{
 let long=self.duration,had=Edit.of(url)
 var c=had?.opened() ?? Cuts(pieces:[Piece(from:0,to:long)])
 self.closeGaps=had?.hasGaps != true
 c.pieces=c.pieces.map{Piece(from:min($0.from,long),to:min($0.to,long))}.filter{$0.length>=Piece.least}
 if c.pieces.isEmpty{c.pieces=[Piece(from:0,to:long)]}
 self.rate(100);self.editWhole=long;self.editMarks=Edit.marks(url,had ?? .all);self.edit=c;self.duration=c.tape(long);self.at=c.tape(c.pieces[0].from)
 }else{self.recall(fromStart:fromStart)}
 self.replayPoint=self.at
 if autoplay{self.begin()}else{self.readyFine()}
 }
 guard hit==nil,decoded != nil else{return}
 let waveform=Player.waveform(input)
 if !waveform.isEmpty{Player.traces.setObject(Trace(waveform),forKey:key,cost:waveform.count*4)}
 DispatchQueue.main.async{if token==self.ticket{self.replaceTrace(waveform)}}
 }
 }
}
let accents:[Color]=[Color(hex:0x63ebb2),Color(hex:0xffb366),Color(hex:0xa33823),Color(hex:0xd7bbff),Color(hex:0x84d9ff),Color(hex:0xeaff59)]
extension Color{
 init(hex:Int){self.init(red:Double((hex>>16)&255)/255,green:Double((hex>>8)&255)/255,blue:Double(hex&255)/255)}
}
struct TrimZones:Equatable {
 let left:CGFloat,right:CGFloat,width:CGFloat
 func hit(_ pt:CGPoint)->Int?{
 // easy to take from outside; inside a short loop some room is left for clicks
 let outer:CGFloat=pt.y<15 ? 18:14,inner=pt.y<15 ? outer:min(outer,max(4,(right-left)*0.3))
 func off(_ d:CGFloat,_ seen:Bool)->CGFloat{seen && d>=(-outer) && d<=inner ? abs(d):.infinity}
 let a=off(pt.x-left,(0...width).contains(left)),b=off(right-pt.x,(0...width).contains(right))
 return min(a,b)<CGFloat.infinity ? (a<=b ? 0:1):nil
 }
 func resized(_ range:ClosedRange<Double>,side:Int,delta:CGFloat,duration:Double)->ClosedRange<Double>{
 let gap=min(0.1,range.upperBound-range.lowerBound)
 if side==0{return max(0,min(range.upperBound-gap,range.lowerBound+delta))...range.upperBound}
 return range.lowerBound...min(duration,max(range.lowerBound+gap,range.upperBound+delta))
 }
}
struct PointerSurface:NSViewRepresentable {
 var zones:TrimZones?=nil
 var scaling:((Double,Double)->Void)?=nil
 var panning:((Double)->Void)?=nil
 /// Points beside the picture that still count as its edge.
 var gutter:CGFloat=0
 var cursor:NSCursor?=nil
 /// Where a click does something of its own.
 var hand:((CGPoint)->Bool)?=nil
 /// The pointer for every place, where there is more than one kind of them.
 var shapes:((CGPoint)->NSCursor?)?=nil
 /// When this changes the pointer is looked at again, also if the mouse rests.
 var turn=0
 let handle:(CGPoint,CGPoint,Bool,Int)->Void
 class Surface:NSView {
 var zones:TrimZones?
 // Cursor rectangles do not hold inside SwiftUI, which puts its arrow back; so the mouse is followed.
 private var area:NSTrackingArea?
 private var shaped=false
 private var grip:NSCursor? // kept while the button is down
 var turn=0{didSet{if turn != oldValue{DispatchQueue.main.async{[weak self] in self?.again()}}}}
 private func again(){
 guard let window,window.isKeyWindow,NSEvent.pressedMouseButtons==0 else{return}
 let place=window.mouseLocationOutsideOfEventStream
 if let e=NSEvent.mouseEvent(with:.mouseMoved,location:place,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:window.windowNumber,context:nil,eventNumber:0,clickCount:0,pressure:0),bounds.contains(convert(place,from:nil)){point(e)}
 }
 override func updateTrackingAreas(){
 super.updateTrackingAreas()
 if let area{removeTrackingArea(area)}
 let new=NSTrackingArea(rect:.zero,options:[.mouseMoved,.mouseEnteredAndExited,.cursorUpdate,.activeInKeyWindow,.inVisibleRect],owner:self)
 addTrackingArea(new);area=new
 }
 func shape(at p:CGPoint)->NSCursor?{if let shapes{return shapes(p)};return zones?.hit(p) != nil ? .resizeLeftRight:(hand?(p)==true ? .pointingHand:cursor)}
 private func point(_ e:NSEvent){
 guard shapes != nil || cursor != nil || zones != nil || hand != nil || shaped else{return}
 let top=window?.contentView.flatMap{v in v.hitTest(v.superview?.convert(e.locationInWindow,from:nil) ?? e.locationInWindow)}
 if top===self,let c=shape(at:spot(e)){
 c.set();shaped=true
 DispatchQueue.main.async{[weak self] in if self?.shaped==true{c.set()}} // after SwiftUI has had its say
 }else if shaped{shaped=false;NSCursor.arrow.set()}
 }
 override func mouseMoved(with e:NSEvent){super.mouseMoved(with:e);point(e)}
 override func mouseEntered(with e:NSEvent){super.mouseEntered(with:e);point(e)}
 override func cursorUpdate(with e:NSEvent){point(e);if !shaped{super.cursorUpdate(with:e)}}
 override func mouseExited(with e:NSEvent){super.mouseExited(with:e);if shaped,NSEvent.pressedMouseButtons==0{shaped=false;NSCursor.arrow.set()}}
 override func viewDidMoveToWindow(){super.viewDidMoveToWindow();if window==nil,shaped{shaped=false;NSCursor.arrow.set()}}
 var scaling:((Double,Double)->Void)?
 var gutter:CGFloat=0
 var cursor:NSCursor?
 var hand:((CGPoint)->Bool)?
 var shapes:((CGPoint)->NSCursor?)?
 private func spot(_ e:NSEvent)->CGPoint{var p=convert(e.locationInWindow,from:nil);p.x-=gutter;return p}
 override func magnify(with event:NSEvent){
 scaling?(max(0.1,1+event.magnification),min(1,max(0,spot(event).x/max(1,bounds.width-2*gutter))))
 }
 var panning:((Double)->Void)?
 override func scrollWheel(with event:NSEvent){
 let x=event.scrollingDeltaX*(event.hasPreciseScrollingDeltas ? 1:10)
 guard let panning,abs(event.scrollingDeltaX)>abs(event.scrollingDeltaY) else{if panning==nil{super.scrollWheel(with:event)};return}
 panning(-x/max(1,bounds.width-2*gutter))
 }
 var send:((CGPoint,CGPoint,Bool,Int)->Void)?
 var origin=CGPoint.zero
 var clicks=1
 override var isFlipped:Bool{true}
 override func acceptsFirstMouse(for event:NSEvent?)->Bool{true}
 override func mouseDown(with e:NSEvent){
 window?.makeFirstResponder(nil);origin=spot(e);clicks=e.clickCount;grip=shape(at:origin);if let grip{grip.set();shaped=true}
 send?(origin,origin,false,clicks)
 }
 override func mouseDragged(with e:NSEvent){grip?.set();send?(origin,spot(e),false,clicks)}
 override func mouseUp(with e:NSEvent){grip=nil;send?(origin,spot(e),true,clicks)}
 }
 func makeNSView(context:Context)->Surface{let v=Surface();updateNSView(v,context:context);return v}
 func updateNSView(_ v:Surface,context:Context){v.gutter=gutter;v.cursor=cursor;v.hand=hand;v.shapes=shapes;v.turn=turn;v.scaling=scaling;v.panning=panning;v.zones=zones;v.send=handle}
}
/// What lies below the waveform: the grid, and the ground of a loop.
private struct TapeGround:View,Equatable{
 let start:Double,span:Double,begin:Double,shown:Double,range:ClosedRange<Double>?,ink:Color,amber:Color
 var body:some View{
  Canvas{ctx,size in
   let w=size.width,h=size.height
   var grid=Path()
   let level=log2(1/span)
   let ticks=40*pow(2.0,floor(level))
   var minor=Path()
   for i in Int(floor(start*ticks))...Int(ceil((start+span)*ticks)){
    let x=(Double(i)/ticks-start)*w/span
    let line=CGRect(x:x,y:0,width:0.6,height:h)
    if i.isMultiple(of:2){grid.move(to:line.origin);grid.addLine(to:CGPoint(x:x,y:h))}
    else{minor.addRect(line)}
   }
   ctx.fill(minor,with:.color(ink.opacity(0.11*(level-floor(level)))))
   for i in 1..<4{let y=h*Double(i)/4;grid.move(to:CGPoint(x:0,y:y));grid.addLine(to:CGPoint(x:w,y:y))}
   ctx.stroke(grid,with:.color(ink.opacity(0.11)),lineWidth:0.6)
   if let r=range{
    let a=w*(r.lowerBound-begin)/shown,b=w*(r.upperBound-begin)/shown
    let selection=Path(CGRect(x:a,y:3,width:b-a,height:h-6))
    ctx.fill(selection,with:.color(amber.opacity(0.12)))
    ctx.stroke(selection,with:.color(amber),lineWidth:1.2)
   }
  }
 }
}
/// The waveform in one colour, and what is in a loop in amber.
private struct TapeBars:View,Equatable{
 let peaks:[Float],outgoing:[Float],handoff:Double,start:Double,span:Double,begin:Double,shown:Double,range:ClosedRange<Double>?,ink:Color,amber:Color
 var body:some View{
  Canvas{ctx,size in
   let w=size.width,mid=size.height/2,bars=max(1,Int(w*1.5)),n=peaks.count,oldCount=outgoing.count
   guard n>0 else{return}
   var plain=Path(),loop=Path()
   for i in 0..<bars{
    let x=Double(i)*w/Double(bars)
    let index=min(n-1,Int((start+Double(i)/Double(bars)*span)*Double(n)))
    let end=min(n,max(index+1,Int((start+Double(i+1)/Double(bars)*span)*Double(n))))
    var peak=Player.level(peaks,index,end)
    if oldCount>0{
     let f=min(1,max(0,(handoff*1.22-x/w)/0.22))
     if f<1{
      let a=min(oldCount-1,index*oldCount/n)
      let b=min(oldCount,max(a+1,end*oldCount/n))
      let old=Player.level(outgoing,a,b)
      peak=old+(peak-old)*Float(f*f*(3-2*f))
     }
    }
    let height=max(0.6,Double(peak)*(mid-7))
    let bar=CGRect(x:x,y:mid-height,width:0.57,height:height*2)
    if range?.contains(begin+x*shown/w)==true{loop.addRect(bar)}else{plain.addRect(bar)}
   }
   ctx.fill(plain,with:.color(ink))
   ctx.fill(loop,with:.color(amber))
  }
 }
}
/// The waveform with the playhead. It is drawn only when it changes: while a song plays, just the line between what was played
/// and what comes goes on. It lies over an empty ground, so that nothing around it has to find its place anew.
private struct TapePlot:View{
 @ObservedObject var p:Player
 @ObservedObject var fade:Head.Fade
 let start:Double,span:Double,begin:Double,shown:Double,width:CGFloat,range:ClosedRange<Double>?,ink:Color,amber:Color
 private func bars(_ ink:Color)->some View{TapeBars(peaks:p.peaks,outgoing:p.outgoing,handoff:p.handoff,start:start,span:span,begin:begin,shown:shown,range:range,ink:ink,amber:amber).equatable()}
 var body:some View{
  let place=TapePlace(width:width,begin:begin,shown:shown)
  Color.black.opacity(0.36).overlay{
   ZStack(alignment:.topLeading){
    TapeGround(start:start,span:span,begin:begin,shown:shown,range:range,ink:ink,amber:amber).equatable()
    bars(ink).modifier(TapePast(head:p.head,place:place,past:true))
    bars(ink.opacity(0.6)).modifier(TapePast(head:p.head,place:place,past:false))
    TapePin(head:p.head,place:place)
   }
  }.contentShape(Rectangle())
 }
}
struct TapePlace{
 let width:CGFloat,begin:Double,shown:Double
 func head(_ at:Double)->Double{width*(at-begin)/shown}
 /// Between two bars, never through one.
 func cut(_ at:Double)->Double{let w=Double(width),bars=Double(max(1,Int(w*1.5)));return min(w+1,max(0,(head(at)*bars/w).rounded(.up)*w/bars))}
}
struct TapePast:ViewModifier{
 @ObservedObject var head:Head
 let place:TapePlace,past:Bool
 func body(content:Content)->some View{let cut=place.cut(head.at);return content.clipShape(TapeCut(from:past ? 0:cut,to:past ? cut:Double(place.width)+1))}
}
private struct TapePin:View{
 @ObservedObject var head:Head
 let place:TapePlace
 var body:some View{
  let x=place.head(head.at),w=Double(place.width)
  TapeHead(x:min(w-2,max(2,x)),width:w,there:x >= -0.1 && x<=w+0.1).fill(.white)
 }
}
struct TapeCut:Shape{let from:Double,to:Double;func path(in r:CGRect)->Path{Path(CGRect(x:from,y:-1,width:max(0,to-from),height:r.height+2))}}
/// The playhead with its flag.
private struct TapeHead:Shape{
 let x:Double,width:Double,there:Bool
 func path(in r:CGRect)->Path{
  guard there else{return Path()}
  let pin=min(width-5,max(5,x));var t=Path()
  t.move(to:CGPoint(x:pin-5,y:0));t.addLine(to:CGPoint(x:pin+5,y:0));t.addLine(to:CGPoint(x:pin+5,y:7));t.addLine(to:CGPoint(x:x,y:12));t.addLine(to:CGPoint(x:pin-5,y:7));t.closeSubpath()
  t.addRect(CGRect(x:x-0.8,y:1,width:1.6,height:r.height-2));return t
 }
}
struct Wave:View,Animatable{
 // Interpolate the two endpoints together so the pin stays at the same screen x.
 var start:Double
 var span:Double
 var animatableData:AnimatablePair<Double,Double>{
 get{.init(start,span)}
 set{
 span=min(1,max(1.0/64,newValue.second))
 start=min(1-span,max(0,newValue.first))
 }
 }
 var expansion:CGFloat=1
 @ObservedObject var p:Player
 let ink:Color
 @State var edge:Int?
 @State private var hoverX:CGFloat?
 @State private var hoverEdge:Int?
 @Environment(\.accessibilityReduceMotion) private var reduceMotion
 @State var draft:ClosedRange<Double>?
 @State var scrub=false
 @State var tracking=false
 let amber=Color(hex:0xffb26b)
 /// The space at both ends inside the frame. A click there means the very beginning or the very end.
 static let gutter:CGFloat=8
 /// The row under the picture in full screen: how far a loop or a chosen piece goes, and the key that takes it away.
 static let foot:CGFloat=34
 /// The moment at a place in the picture. A hair's breadth is a tenth of a second when a whole song is shown, so the first
 /// points are the very beginning, also when just a little of it is hidden on the left.
 static func moment(_ x:Double,_ width:Double,_ begin:Double,_ shown:Double)->Double{
 x<=3 && begin<=shown*0.15 ? 0:begin+max(0,min(shown,x*shown/width))
 }
 struct Gutters:Shape{let width:CGFloat;func path(in r:CGRect)->Path{Path(r.insetBy(dx:-width,dy:0))}}
 var body:some View{
 if p.edit != nil{EditTape(start:start,span:span,expansion:expansion,p:p,ink:ink)}else{tape}
 }
 private var tape:some View{
 GeometryReader{box in
 let w=max(1,box.size.width),d=max(0.00001,p.duration)*span,begin=start*p.duration
 let r=draft ?? p.shownRange
 let selectionRange=draft ?? p.shownRange
 let top=p.crown(expansion),height=max(1,box.size.height-Self.foot*expansion-top)
 let zones=selectionRange.map{TrimZones(left:($0.lowerBound-begin)*w/d,right:($0.upperBound-begin)*w/d,width:w)}
 let active=edge ?? hoverEdge
 ZStack(alignment:.topLeading){
 TapePlot(p:p,fade:p.head.fade,start:start,span:span,begin:begin,shown:d,width:w,range:r,ink:ink,amber:amber).frame(width:w,height:height).part("plot").offset(y:top)
 if let r=selectionRange, expansion>0.01 {
 let lo=w*(r.lowerBound-begin)/d,hi=w*(r.upperBound-begin)/d
 let left=max(0,lo),right=min(w,hi)
 if right >= left{
 LoopCaption(p:p,range:r,left:left,right:right,width:w,ink:amber,editing:draft != nil)
 .frame(width:w,height:Self.foot).offset(y:height+top).opacity(expansion)
 }
 ForEach(0..<2,id:\.self){side in
 let x=side==0 ? lo:hi
 if x>=0 && x<=w{
 let shift=hi-lo<20 ? (side==0 ? -7.0:7.0):0.0
 Path{t in
 t.move(to:CGPoint(x:x+shift-6,y:top-12));t.addLine(to:CGPoint(x:x+shift+6,y:top-12));t.addLine(to:CGPoint(x:x,y:top));t.closeSubpath()
 }.fill(active==side ? .white:amber).allowsHitTesting(false)
 Group{
 Rectangle().fill(amber.opacity(0.26)).frame(width:18,height:max(0,height-6)).offset(x:x-9,y:top+3).allowsHitTesting(false).opacity(active==side ? 1:0).animation(reduceMotion ? nil:.easeOut(duration:0.14),value:active==side)
 Rectangle().fill(Color.white).frame(width:3,height:max(0,height-6)).offset(x:x-1.5,y:top+3).allowsHitTesting(false).opacity(active==side ? 1:0).animation(reduceMotion ? nil:.easeOut(duration:0.14),value:active==side)
 }
 }
 }
 }
 PointerSurface(zones:zones,scaling:{factor,fraction in p.scale(factor,fraction)},panning:{p.pan($0)},gutter:Self.gutter){origin,pos,ended,_ in
 guard p.duration>0 else{return}
 if !tracking{
 tracking=true
 edge=zones?.hit(origin)
 scrub = !p.studio || (origin.y<top+15 && abs(origin.x-w*(p.at-begin)/d)<12)
 }
 if let side=edge,let original=p.region,let zones{
 let resized=zones.resized(original,side:side,delta:(pos.x-origin.x)*d/w,duration:p.duration)
 if ended{
 if abs(pos.x-origin.x)>2{p.resize(resized)}
 else{p.seek(Self.moment(pos.x,w,begin,d))} // only a click
 draft=nil;edge=nil;tracking=false;scrub=false;hoverEdge=nil
 }else{draft=resized}
 return
 }
 if p.studio && origin.y<top{tracking=false;return}
 let a=Self.moment(origin.x,w,begin,d),b=Self.moment(pos.x,w,begin,d)
 if ended{
 if !scrub && abs(pos.x-origin.x)>2 && abs(a-b)>=0.1{p.loop(a,b)}else{p.seek(b)}
 tracking=false;draft=nil;scrub=false
 }else if scrub{p.hold(b)}
 else if abs(pos.x-origin.x)>2{draft=min(a,b)...max(a,b)}
 }
 .frame(width:w+2*Self.gutter,height:height+top)
 .onContinuousHover{phase in
 switch phase{
 case .active(let pt):let x=pt.x-Self.gutter;hoverEdge=zones?.hit(CGPoint(x:x,y:pt.y));hoverX=min(w,max(0,x))
 case .ended:hoverEdge=nil;hoverX=nil
 }
 }
 .offset(x:-Self.gutter) // after the hovering, or that would be told places 8 points too far left
 .help(hoverEdge != nil ? "Drag to move the edge of the loop":p.studio ? "Pinch to zoom · Swipe with two fingers to move along · Click to move the playhead · Drag to select a loop":"Click or drag to move the playhead")
 if let hoverX,p.duration>0,!tracking,hoverEdge==nil{
 let ms=Int((1000*min(p.duration,Self.moment(hoverX,w,begin,d))).rounded())
 Group{
 Rectangle().fill(ivory.opacity(0.65)).frame(width:1,height:height).position(x:hoverX,y:top+height/2)
 Text(String(format:"%d:%02d.%03d",ms/60000,(ms/1000)%60,ms%1000))
 .font(.system(size:11,weight:.semibold,design:.monospaced)).foregroundStyle(ivory)
 .padding(.horizontal,7).padding(.vertical,4).background(.black.opacity(0.9),in:RoundedRectangle(cornerRadius:4))
 .position(x:min(w-42,max(42,hoverX)),y:top+(p.studio ? 18:14))
 }.allowsHitTesting(false)
 }
 if !p.marks.isEmpty && p.duration>0{
 TapeLayer(player:p,marks:p.marks,width:w,top:top,bottom:height+top,begin:begin,span:d)
 }
 }.frame(width:w,height:box.size.height,alignment:.topLeading).clipShape(Gutters(width:Self.gutter))

 }
 }
}
extension Player{
 var parts:[String]{
 let stem=file?.deletingPathExtension().lastPathComponent ?? ""
 if stem.hasSuffix("] - audio") || stem.hasSuffix("] - video"){
 let name=String(stem.dropLast(9)).components(separatedBy:" [").dropLast().joined(separator:" [")
 let artist=file?.deletingLastPathComponent().lastPathComponent.components(separatedBy:" + ").last ?? "YouTube"
 return [artist,name]
 }
 return stem.components(separatedBy:" - ")
 }
 var title:String{file==nil ? "No song yet" : parts.count>1 ? parts.dropFirst().joined(separator:" - ") : parts[0]}
 var artist:String{file==nil ? "Choose one in the library":parts.count>1 ? parts[0] : "Local file"}
}
/// One line. When it is too long for its place it goes by, very slowly, while the music plays. After that it goes on to its beginning and rests.
struct Crawl:View{
 let text:String,size:CGFloat,going:Bool
 @State private var full:CGFloat=0
 @State private var have:CGFloat=0
 @Environment(\.accessibilityReduceMotion) private var reduced
 var body:some View{
  let long = !reduced && have>0 && full>have+1
  Text(text).lineLimit(1).contentTransition(.opacity).animation(reduced ? nil:.easeInOut(duration:0.22),value:text).foregroundStyle(.white.opacity(0.72)).opacity(long ? 0:1)
  .onGeometryChange(for:CGFloat.self){$0.size.width}action:{have=$0}
  .background{Text(text).lineLimit(1).fixedSize().hidden().onGeometryChange(for:CGFloat.self){$0.size.width}action:{full=$0}}
  .overlay{if long{Band(text:text,size:size,going:going).allowsHitTesting(false)}}
  .font(.system(size:size)).accessibilityElement(children:.ignore).accessibilityLabel(text)
 }
 /// The system moves the layers, so it costs the app nothing.
 struct Band:NSViewRepresentable{
  let text:String,size:CGFloat,going:Bool
  func makeNSView(context:Context)->Strip{Strip()}
  func updateNSView(_ v:Strip,context:Context){v.show(text,size);v.going=going}
 }
 final class Strip:NSView{
  static let speed=11.0,hold=3.0,gap=44.0 // points in a second, seconds at the beginning, points between the end and the beginning
  let band=CALayer(),edge=CAGradientLayer(),words=[CATextLayer(),CATextLayer()]
  private var text="",size:CGFloat=0,long:CGFloat=0,start:CFTimeInterval?
  var going=false{didSet{if going != oldValue{steer()}}}
  private var way:Double{long+Self.gap}
  private var round:Double{Self.hold+way/Self.speed}
  override var isFlipped:Bool{true}
  override init(frame:NSRect){
   super.init(frame:frame);wantsLayer=true;layer?.addSublayer(band);words.forEach(band.addSublayer)
   edge.startPoint=CGPoint(x:0,y:0.5);edge.endPoint=CGPoint(x:1,y:0.5);edge.colors=[1,1,1,0].map{CGColor(gray:0,alpha:$0)};layer?.mask=edge
  }
  required init?(coder:NSCoder){nil}
  func show(_ text:String,_ size:CGFloat){
   guard text != self.text || size != self.size else{return}
   self.text=text;self.size=size
   let line=NSAttributedString(string:text,attributes:[.font:NSFont.systemFont(ofSize:size),.foregroundColor:NSColor(white:1,alpha:0.72)])
   long=ceil(line.size().width);words.forEach{$0.string=line};start=nil;needsLayout=true;steer()
  }
  override func layout(){
   super.layout();CATransaction.begin();CATransaction.setDisableActions(true)
   let h=bounds.height,w=max(1,bounds.width)
   band.frame=CGRect(x:0,y:0,width:2*long+Self.gap,height:h)
   for (i,l) in words.enumerated(){l.frame=CGRect(x:Double(i)*way,y:0,width:long+2,height:h);l.contentsScale=window?.backingScaleFactor ?? 2}
   edge.frame=bounds;edge.locations=[0,NSNumber(value:min(0.3,12/w)),NSNumber(value:max(0.7,1-16/w)),1]
   CATransaction.commit()
  }
  override func viewDidMoveToWindow(){super.viewDidMoveToWindow();start=nil;needsLayout=true;steer()}
  override func viewDidChangeBackingProperties(){super.viewDidChangeBackingProperties();needsLayout=true}
  /// Off it goes, or to the end of this round.
  private func steer(){
   guard window != nil else{return}
   let now=CACurrentMediaTime();var times=Float.infinity
   if !going{
    guard let start else{band.removeAllAnimations();edge.removeAllAnimations();return}
    let u=(now-start)/round
    if u.truncatingRemainder(dividingBy:1)*round<=Self.hold{self.start=nil;steer();return}
    times=Float(u.rounded(.up))
   }else if start==nil || band.animation(forKey:"by")==nil{start=now} // it may have come to rest meanwhile
   func run(_ l:CALayer,_ path:String,_ values:[Any],_ at:[Double]){
    let a=CAKeyframeAnimation(keyPath:path);a.values=values;a.keyTimes=at.map{NSNumber(value:$0/round)};a.duration=round;a.repeatCount=times
    a.beginTime=l.convertTime(start!,from:nil);a.preferredFrameRateRange=CAFrameRateRange(minimum:24,maximum:60,preferred:30);l.add(a,forKey:"by")
   }
   run(band,"transform.translation.x",[0,0,-way],[0,Self.hold,round])
   let open=edge.colors!,shut=[0,1,1,0].map{CGColor(gray:0,alpha:$0)}
   run(edge,"colors",[open,open,shut,shut,open],[0,Self.hold,Self.hold+1,round-1,round])
  }
 }
}
/// Where the song is and how long it is, in seconds. It is written anew once a second.
private struct Clock:View{
 @ObservedObject var second:Head.Second
 let duration:Double
 private func text(_ s:Int)->String{String(format:"%d:%02d",s/60,s%60)}
 var body:some View{Text(text(second.now)+" / "+text(Int(duration)))}
}
struct Deck:View {
 @Environment(\.caseID) private var skin
 private var ivory:Color{CaseStyle(skin).text}
 private var fire:Color{CaseStyle(skin).glow}
 @Environment(\.accessibilityReduceMotion) private var reduced
 @ObservedObject var player:Player
 let style:Int
 let wide:Bool
 var phase:CGFloat=1
 var available:CGFloat=1400
 var bankWidth:CGFloat{Slot.allCases.reduce(-12){$0+$1.width+12}}
 var bankScale:CGFloat{min(1,max(0.25,(available-265)/bankWidth))}
 var reveal:CGFloat{min(1,max(0,(phase-0.18)/0.82))}

 @AppStorage("noir") var noir=true
 var tint:Color{ivory}
 var title:String{player.title}
 var artist:String{player.problem.isEmpty ? player.artist:player.problem}
 var format:String{player.file?.pathExtension.uppercased() ?? ""}
 var body:some View{
 VStack(spacing:10){
 HStack(spacing:12*reveal){
 HStack(spacing:12){
 Tray(player:player,size:wide ? 78+20*phase:78,skin:CaseStyle(skin).id,changes:wide)
 .anchorPreference(key:DiscAnchor.self,value:.bounds){$0}.part("record")
 VStack(alignment:.leading,spacing:4){
 HStack{Circle().fill(fire).frame(width:5,height:5).shadow(color:fire,radius:3);Text(format).font(.system(size:10,weight:.bold,design:.monospaced)).tracking(1.5).foregroundStyle(fire)}.part("kind")
 Text(title).contentTransition(.opacity).animation(reduced ? nil:.easeInOut(duration:0.22),value:title).font(.system(size:17+4*phase,weight:.semibold)).foregroundStyle(ivory).lineLimit(1).help(title).part("title")
 Crawl(text:artist,size:12,going:player.isPlaying).help(artist).part("artist")
 }.frame(maxWidth:.infinity,alignment:.leading)
 if phase<0.3{
 HStack(spacing:12){transportKeys(false);MiniGain(p:player).part("gain")}
 .fixedSize().opacity(Double(max(0,1-phase*4))).frame(width:CGFloat(138)*(CGFloat(1)-phase/CGFloat(0.3))).clipped()
 }
 }.padding(.horizontal,12).frame(height:86+20*phase).glassPanel().part("display")
 if reveal>0{
 HStack(spacing:12){
 ForEach(Slot.allCases){BoardView(p:player,slot:$0).fixedSize().part($0.part)}
 }.fixedSize().scaleEffect(bankScale,anchor:.trailing)
 .frame(width:bankWidth*bankScale*reveal,alignment:.trailing).clipped().opacity(reveal)
 .allowsHitTesting(phase>=0.999)
 }
 }
 Wave(start:player.offset,span:1/player.zoom,expansion:phase,p:player,ink:ivory).frame(minHeight:66,maxHeight:.infinity).padding(.horizontal,Wave.gutter).padding(.top,(player.tagged ? 2:6)*(1-phase)).padding(.bottom,6*(1-phase)).glassPanel().part("wave")
 if wide{
 let opening:CGFloat=min(1,phase*2),lift:CGFloat=opening*10-10
 transport.fixedSize(horizontal:false,vertical:true)
 .frame(height:70*opening).opacity(Double(max(0,phase*2-1)))
 .padding(.top,lift).allowsHitTesting(phase>=0.999)
 }
 }.padding(12).editQuestions(player)
 }
 func transportKeys(_ wide:Bool)->some View{
 VStack(spacing:5){
 HStack(spacing:18){
 if wide{Button{player.seek(player.at-5)}label:{Image(systemName:"gobackward.5")}.buttonStyle(TransportKey(sign:18)).help("Back 5 seconds").part("back")}
 Button{player.toggle()}label:{Image(systemName:player.isPlaying ? "pause.fill":"play.fill").contentTransition(.symbolEffect(.replace)).animation(reduced ? nil:.easeOut(duration:0.14),value:player.isPlaying)}.buttonStyle(TransportKey(keyDown:player.spaceDown)).accessibilityLabel(player.isPlaying ? "Pause":"Play").disabled(player.duration==0).part("play")
 if wide{Button{player.seek(player.at+5)}label:{Image(systemName:"goforward.5")}.buttonStyle(TransportKey(sign:18)).help("Forward 5 seconds").part("forward")}
 }
 Clock(second:player.head.second,duration:player.duration).font(.system(size:12,weight:.medium,design:.monospaced)).foregroundStyle(fire).padding(.horizontal,8).padding(.vertical,3).glassPanel(3).part("time")
 }
 }
 var transport:some View{
 ZStack{
 HStack{
 Word("ZOOM").engraved().part("zoomword")
 HStack(spacing:0){
 Button{player.zoomAtPin(0.5)}label:{Image(systemName:"minus.magnifyingglass").font(.system(size:13,weight:.semibold))}.buttonStyle(LowKey(side:9))
 Button{player.zoomAtPin(1/player.zoom)}label:{Word(String(format:"%.1f×",player.zoom)).frame(width:44,height:36).contentShape(Rectangle())}.buttonStyle(.plain).foregroundStyle(ivory).help("Reset zoom")
 Button{player.zoomAtPin(2)}label:{Image(systemName:"plus.magnifyingglass").font(.system(size:13,weight:.semibold))}.buttonStyle(LowKey(side:9))
 }.glassPanel().part("zoom")
 Button{player.addMark()}label:{
 HStack(spacing:7){Image(systemName:"bookmark").font(.system(size:12,weight:.semibold));Word("MARK")}
 }.buttonStyle(LowKey()).help(player.fullEdit ? "Mark this place  (M)":"Mark this place  (B)").accessibilityLabel("Mark this place").disabled(player.duration==0 || player.editSaving).opacity(player.editSaving ? 0.4:1)
 .glassPanel().part("mark").padding(.leading,6)
 Spacer()
 if player.edit != nil{EditKeys(p:player).glassPanel().part("loop")}else{
 HStack(spacing:0){
 Button{player.toggleLoop()}label:{
 HStack(spacing:7){Image(systemName:"repeat").font(.system(size:12,weight:.semibold));Word("LOOP")}
 }.buttonStyle(LowKey(on:player.region != nil)).help(player.region==nil ? "Loop from the playhead  (L)":"Clear the loop  (L)").accessibilityLabel(player.region==nil ? "Loop "+player.secondsText:"Clear the loop").disabled(player.duration==0)
 LoopLength(p:player)
 }.glassPanel().part("loop")
 }
 }.font(.system(size:12,weight:.semibold,design:.monospaced)).padding(.horizontal,8)
 transportKeys(true)
 }
 }
}

struct LoopLength:View{
 @Environment(\.caseID) private var skin
 private var fire:Color{CaseStyle(skin).glow}
 @ObservedObject var p:Player
 @State var start:Double?
 @State var hover=false
 var body:some View{
 HStack(spacing:4){
 Word(p.secondsText)
 Image(systemName:"chevron.up.chevron.down").font(.system(size:9,weight:.bold))
 }.frame(width:70,height:36).foregroundStyle(hover || start != nil ? .white:fire)
 .background(fire.opacity(hover || start != nil ? 0.18:0.04))
 .overlay(PointerSurface{origin,pos,ended,clicks in
 if clicks==2{if ended{start=nil;p.setSeconds(5)};return}
 if start==nil{start=p.currentLength}
 let diff=((origin.y-pos.y)/6).rounded()
 if diff != 0{
 let maxLength=max(1,ceil(p.duration-(p.activeLoop?.lowerBound ?? 0)))
 let value=min(maxLength,max(1,(start ?? 5).rounded()+diff))
 if ended{p.setSeconds(value)}else{p.trialSeconds=value}
 }else{p.trialSeconds=nil}
 if ended{start=nil}
 })
 .onHover{hover=$0}.onDisappear{p.trialSeconds=nil;start=nil}
 .help("Drag up or down to set the loop length · Double-click for 5 seconds")
 .accessibilityElement(children:.ignore).accessibilityLabel("Loop length").accessibilityValue(p.secondsText)
 .accessibilityAdjustableAction{d in p.setSeconds(p.currentLength+(d == .increment ? 1:-1))}
 }
}

/// What stands under a loop: a cross that ends it. Under a piece of a song that is being edited: a waste basket.
struct CaptionKey:View{
 var symbol="xmark"
 let ink:Color,label:String
 let act:()->Void
 @State private var hover=false
 var body:some View{
 Button{act();hover=false}label:{
 Image(systemName:symbol).font(.system(size:symbol=="xmark" ? 22:18,weight:.bold)).foregroundStyle(hover ? Color.white:ink.opacity(0.72)).frame(width:40,height:32).background(hover ? Color.orange.opacity(0.35):Color.clear,in:Circle()).shadow(color:ink.opacity(hover ? 1:0),radius:4).contentShape(Rectangle())
 }.buttonStyle(.plain).onHover{hover=$0}.animation(.easeOut(duration:0.12),value:hover).accessibilityLabel(label)
 }
}
struct LoopCaption:View{
 let p:Player
 let range:ClosedRange<Double>
 let left:CGFloat,right:CGFloat,width:CGFloat
 let ink:Color
 let editing:Bool
 static func mid(_ l:CGFloat,_ r:CGFloat,_ w:CGFloat)->CGFloat{
 min(w-104,max(104,(l+r)/2))
 }
 func time(_ t:Double)->String{
 if range.upperBound-range.lowerBound<1 {
 let v=Int((t*10).rounded())
 return String(format:"%d:%02d.%d",v/600,(v/10)%60,v%10)
 }
 return String(format:"%d:%02d",Int(t)/60,Int(t)%60)
 }
 var body:some View{
 let center=Self.mid(left,right,width)
 let a=max(70,min(left,center-34))
 let b=min(width-70,max(right,center+34))
 ZStack(alignment:.topLeading){
 Path{path in
 path.move(to:CGPoint(x:a,y:17));path.addLine(to:CGPoint(x:center-18,y:17))
 path.move(to:CGPoint(x:center+18,y:17));path.addLine(to:CGPoint(x:b,y:17))
 }.stroke(ink.opacity(0.75),style:StrokeStyle(lineWidth:1.6,dash:[5,4])).allowsHitTesting(false)
 CaptionKey(ink:ink,label:"Delete the loop"){p.clearLoop()}.help("Delete the loop").allowsHitTesting(!editing).position(x:center,y:17)
 Button{p.seek(range.lowerBound)}label:{
 Text(time(range.lowerBound)).frame(width:64,height:30,alignment:.trailing).contentShape(Rectangle())
 }.help("Go to the start of the loop").position(x:a-38,y:17).allowsHitTesting(!editing)
 Text(time(range.upperBound)).frame(width:64,height:30,alignment:.leading).position(x:b+38,y:17).allowsHitTesting(false)
 }.font(.system(size:15,weight:.semibold,design:.monospaced)).lineLimit(1).minimumScaleFactor(0.72).foregroundStyle(ink).buttonStyle(.plain)
 }
}

struct TapeMark:Identifiable,Codable,Equatable {
 let id:UUID
 var time:Double
 let index:Int
 var name:String?=nil // what was written on it, in place of the letter
 var label:String{name ?? letter}
 var letter:String{
 var n=index+1, name=""
 while n>0{n-=1;name=String(UnicodeScalar(65+n%26)!)+name;n/=26}
 return name
 }
}
extension Player{
 private var markKey:String?{file.map{"tapeMarks."+($0.standardizedFileURL.path)}}
 func readMarks(){
 guard let markKey,let data=UserDefaults.standard.data(forKey:markKey),
 let saved=try? JSONDecoder().decode([TapeMark].self,from:data) else{marks=[];return}
 marks=saved
 }
 private func saveMarks(){
 guard let markKey else{return}
 if marks.isEmpty{UserDefaults.standard.removeObject(forKey:markKey)}
 else if let data=try? JSONEncoder().encode(marks){UserDefaults.standard.set(data,forKey:markKey)}
 }
 /// While editing, the marks at their places on the tape.
 func shownMarks(_ cuts:Cuts?)->[TapeMark]{
 guard let cuts else{return marks}
 return editMarks.filter{!cuts.shut($0.time)}.map{var m=$0;m.time=cuts.tape(m.time);return m}
 }
 /// The marks are the same ones as outside of editing: a change counts at once, whatever becomes of the edit.
 private func changeMarks(naming id:UUID?=nil,_ change:(inout [TapeMark])->Void){
 guard let file,let cuts=edit,!editSaving else{return}
 if id==nil || editPast.last?.naming != id{editPast.append(EditStep(cuts:cuts,marks:editMarks,naming:id))} // a text is one step, not one for each letter
 change(&editMarks);Edit.keep(file,editMarks)
 }
 func addMark(){
 if let edit{
 guard duration>0,!shownMarks(edit).contains(where:{abs($0.time-at)<0.02}) else{return}
 let used=Set(editMarks.map{$0.index}),index=(0...editMarks.count).first{!used.contains($0)} ?? editMarks.count,m=TapeMark(id:UUID(),time:edit.file(at),index:index)
 changeMarks{$0.append(m)};return
 }
 guard file != nil,duration>0,!marks.contains(where:{abs($0.time-at)<0.02}) else{return}
 let used=Set(marks.map{$0.index})
 let index=(0...marks.count).first{!used.contains($0)} ?? marks.count
 marks.append(TapeMark(id:UUID(),time:at,index:index));saveMarks()
 }
 func nameMark(_ id:UUID,_ text:String){
 if edit != nil{
 guard let i=editMarks.firstIndex(where:{$0.id==id}) else{return}
 let text=text.trimmingCharacters(in:.whitespacesAndNewlines),new=text.isEmpty || text==editMarks[i].letter ? nil:text
 if editMarks[i].name != new{changeMarks(naming:id){$0[i].name=new}}
 return
 }
 guard let i=marks.firstIndex(where:{$0.id==id}) else{return}
 let text=text.trimmingCharacters(in:.whitespacesAndNewlines),new=text.isEmpty || text==marks[i].letter ? nil:text
 if marks[i].name != new{marks[i].name=new;saveMarks()}
 }
 func reviseMark(_ id:UUID,to time:Double?){
 if edit != nil{ // a moment of the file
 guard let i=editMarks.firstIndex(where:{$0.id==id}) else{return}
 changeMarks{if let time{$0[i].time=min(self.editWhole,max(0,time))}else{$0.remove(at:i)}}
 return
 }
 guard let i=marks.firstIndex(where:{$0.id==id}) else{return}
 if let time{marks[i].time=min(duration,max(0,time))}else{marks.remove(at:i)}
 saveMarks()
 }
}
extension NSCursor{
 /// Where something drawn takes its place.
 static let unseen=NSCursor(image:NSImage(size:NSSize(width:16,height:16),flipped:false){_ in true},hotSpot:.zero)
 /// [ and ]: which edge the mouse has hold of.
 static let brackets:[NSCursor]=[0,1].map{side in
  let size=NSSize(width:20,height:26)
  let image=NSImage(size:size,flipped:false){r in
   let path=NSBezierPath(),inner:CGFloat=side==0 ? 13.5:6.5,back:CGFloat=side==0 ? 6.5:13.5
   path.move(to:NSPoint(x:inner,y:4));path.line(to:NSPoint(x:back,y:4));path.line(to:NSPoint(x:back,y:22));path.line(to:NSPoint(x:inner,y:22))
   path.lineCapStyle = .square;path.lineJoinStyle = .miter
   path.lineWidth=5.5;NSColor.black.setStroke();path.stroke()
   path.lineWidth=2.8;NSColor.white.setStroke();path.stroke()
   return true
  }
  return NSCursor(image:image,hotSpot:NSPoint(x:side==0 ? 6.5:13.5,y:13))
 }
}
extension Player{
 var tagged:Bool{edit==nil ? !marks.isEmpty:!editMarks.isEmpty}
 /// The room above the picture of the sound: for the tags of the marks, in full screen also for the edges of a loop.
 func crown(_ expansion:CGFloat)->CGFloat{let small:CGFloat=tagged ? 20:0;return small+(24-small)*expansion}
}
/// The text of a tag while it is being changed: the same letters in the same place, with a caret or a light over what is chosen.
private struct TagText:View{
 let text:String,empty:String,face:NSFont,selection:NSRange,wide:CGFloat
 @State private var lit=true
 private func long(_ s:String)->CGFloat{(s as NSString).size(withAttributes:[.font:face]).width}
 var body:some View{
 let ns=text as NSString,a=min(ns.length,max(0,selection.location)),b=min(ns.length,a+max(0,selection.length))
 let whole=long(text),x=long(ns.substring(to:a)),y=long(ns.substring(to:b)),shift=whole>wide ? min(0,max(wide-whole,wide*0.7-y)):(wide-whole)/2
 ZStack(alignment:.leading){
 if b>a{RoundedRectangle(cornerRadius:1.5).fill(.white.opacity(0.45)).frame(width:y-x+2,height:15).offset(x:shift+x-1)}
 Text(text.isEmpty ? empty:text).font(.system(size:13,weight:.bold,design:.serif)).italic().fixedSize().foregroundStyle(.black.opacity(text.isEmpty ? 0.3:0.82)).offset(x:text.isEmpty ? (wide-long(empty))/2:shift)
 if a==b{Rectangle().fill(.black.opacity(lit ? 0.8:0)).frame(width:1.2,height:14).offset(x:text.isEmpty ? (wide-long(empty))/2:shift+x)}
 }.frame(width:wide,height:17,alignment:.leading).clipped().allowsHitTesting(false).accessibilityHidden(true)
 .task(id:selection){lit=true;while !Task.isCancelled{try? await Task.sleep(for:.milliseconds(530));if !Task.isCancelled{lit.toggle()}}}
 }
}
struct TapeLayer:View{
 @ObservedObject var player:Player
 let marks:[TapeMark]
 let width:CGFloat,top:CGFloat,bottom:CGFloat,begin:Double,span:Double
 var cuts:Cuts?=nil // while editing the marks have the times of the file
 var aside:CGFloat=0 // at the right end something else stands in the row of the tags
 @State private var moving:UUID?
 @State private var delta=0.0
 @State private var writing:UUID? // its text is being changed
 @State private var text=""
 @State private var before=""
 @State private var chosen=NSRange(location:0,length:0) // in the text that is being changed
 @State private var soon:DispatchWorkItem?
 @State private var doomed:TapeMark?
 @State private var asking=false
 @FocusState private var focused:Bool
 private struct Placement:Identifiable{
 let mark:TapeMark
 let x:Double,y:Double,wide:Double,center:Double
 var id:UUID{mark.id}
 }
 private static let face:NSFont={
 let f=NSFont.systemFont(ofSize:13,weight:.bold),d=f.fontDescriptor.withDesign(.serif) ?? f.fontDescriptor
 return NSFont(descriptor:d.withSymbolicTraits([.bold,.italic]),size:13) ?? f
 }()
 private func breadth(_ m:TapeMark)->Double{
 let most=min(Double(width)*0.6,bottom-top>100 ? 180:110)
 let w=((writing==m.id && !text.isEmpty ? text:m.label) as NSString).size(withAttributes:[.font:Self.face]).width
 return min(most,max(24,Double(w.rounded(.up))+13))
 }
 private func write(_ m:TapeMark){before=m.name ?? "";text=m.label;chosen=NSRange(location:0,length:(text as NSString).length);writing=m.id}
 private func finish(){writing=nil;focused=false;player.typing=false}
 /// One row above the picture. Tags that would lie on each other move aside, as little as possible; their lines still lead to
 /// the exact place. If there is no room for all of them they get narrower.
 private func along(_ s:Double)->Double{cuts?.tape(s) ?? s}
 private var placements:[Placement]{
 let on=marks.filter{cuts?.shut($0.time) != true}.sorted{$0.time<$1.time}.map{($0,((along($0.time)-begin)*width/span))}.filter{$0.1 >= -0.01 && $0.1<=width+0.01}
 guard !on.isEmpty else{return []}
 let n=Double(on.count),room=Double(width-aside)-2
 var wide=on.map{breadth($0.0)},most=wide.max()!,gap=2.0
 while most>24,wide.reduce(0,+)+gap*(n-1)>room{most-=2;wide=zip(wide,on).map{$1.0.id==writing ? $0:min($0,max(24,most))}}
 let total=wide.reduce(0,+)
 if n>1,total+gap*(n-1)>room{gap=(room-total)/(n-1)}
 var from=[Double](),sum=0.0;for w in wide{from.append(sum);sum+=w+gap} // where each begins if they stand side by side
 var groups=[(at:Double,count:Int)]() // tags that touch move together, to the middle of where they want to be
 for i in on.indices{
 var g=(at:on[i].1-wide[i]/2-from[i],count:1)
 while let l=groups.last,l.at>g.at{g=((l.at*Double(l.count)+g.at*Double(g.count))/Double(l.count+g.count),l.count+g.count);groups.removeLast()}
 groups.append(g)
 }
 let shift=groups.flatMap{Array(repeating:max(1,min(1+room-(sum-gap),$0.at)),count:$0.count)}
 return on.indices.map{.init(mark:on[$0].0,x:on[$0].1,y:top-9,wide:wide[$0],center:shift[$0]+from[$0]+wide[$0]/2)}
 }
 var body:some View{
 ZStack(alignment:.topLeading){
 ForEach(placements){point in
 let m=point.mark
 let tint=Color(hex:[0xf5c67f,0xe38969,0xa4cabc][m.index%3])
 let dragging=moving==m.id
 let x=min(width,max(0,point.x+(dragging ? delta:0)))
 let wide=point.wide,center=dragging ? max(wide/2+1,min(width-aside-wide/2-1,point.center+delta)):point.center,open=writing==m.id
 let shown=begin+x/width*span,seconds=cuts?.file(shown) ?? shown
 Group{
 Path{path in
 path.move(to:CGPoint(x:center,y:point.y+6))
 path.addLine(to:CGPoint(x:x,y:point.y+14))
 path.addLine(to:CGPoint(x:x,y:bottom))
 }.stroke(tint.opacity(dragging ? 1:0.72),lineWidth:dragging ? 1.5:0.85)
 ZStack{
 Path{path in
 path.move(to:CGPoint(x:2,y:0));path.addLine(to:CGPoint(x:wide,y:0))
 path.addLine(to:CGPoint(x:wide-2,y:17));path.addLine(to:CGPoint(x:wide/2+2,y:17))
 path.addLine(to:CGPoint(x:wide/2,y:21));path.addLine(to:CGPoint(x:wide/2-2,y:17))
 path.addLine(to:CGPoint(x:0,y:17));path.closeSubpath()
 }.fill(LinearGradient(colors:[tint,tint.opacity(0.95),tint],startPoint:.top,endPoint:.bottom))
 HStack(spacing:2){ForEach(0..<max(1,Int(wide*7/24)),id:\.self){_ in Rectangle().fill(.white.opacity(0.11)).frame(width:1,height:16)}}.offset(y:-2)
 if open{
 TagText(text:text,empty:m.letter,face:Self.face,selection:chosen,wide:wide-7).offset(y:-2)
 // the keyboard goes to a field that is not seen, so the tag looks as it always does
 TextField("",text:$text).textFieldStyle(.plain).multilineTextAlignment(.center)
 .font(.system(size:13,weight:.bold,design:.serif)).italic().foregroundStyle(.black.opacity(0.88)).tint(.black)
 .focused($focused).padding(.horizontal,5).offset(y:-2).opacity(0.011).accessibilityLabel("Text on the mark")
 .onReceive(NotificationCenter.default.publisher(for:NSTextView.didChangeSelectionNotification)){n in if focused,let v=n.object as? NSTextView,v.isFieldEditor{chosen=v.selectedRange()}}
 .onAppear{DispatchQueue.main.async{player.typing=true;focused=true}}
 .onChange(of:text){player.nameMark(m.id,text)}
 .onSubmit{finish()}
 .onExitCommand{player.nameMark(m.id,before);finish()}
 .onChange(of:focused){if !focused,writing==m.id{finish()}}
 }else{
 Text(m.label).font(.system(size:13,weight:.bold,design:.serif)).italic().lineLimit(1).foregroundStyle(.black.opacity(0.82)).padding(.horizontal,3).offset(y:-2)
 }
 }.frame(width:wide,height:21).part("tag."+m.id.uuidString).rotationEffect(.degrees((m.index%2==0 ? -5:5)*24/wide))
 .shadow(color:.black.opacity(0.7),radius:1,y:1).position(x:center,y:point.y)
 if dragging{
 Text(String(format:"%d:%02d.%03d",Int(seconds)/60,Int(seconds)%60,Int(seconds*1000)%1000))
 .font(.system(size:11,design:.monospaced)).foregroundStyle(ivory).padding(3).background(.black.opacity(0.9))
 .position(x:min(width-40,max(40,x)),y:min(bottom-10,point.y+25))
 }
 }.allowsHitTesting(open).opacity(cuts != nil && !dragging && !open && cuts!.song(m.time)==nil ? 0.45:1).zIndex(dragging || open ? 1:0)
 if !open{PointerSurface(panning:{player.pan($0*wide/width)}){origin,pos,ended,clicks in
 let dx=pos.x-origin.x
 if ended{
 moving=nil;delta=0
 if abs(dx)>2{player.reviseMark(m.id,to:cuts.map{$0.file($0.tape(m.time)+dx*span/width)} ?? m.time+dx*span/width)}
 else if clicks>=2{soon?.cancel();soon=nil;doomed=m;asking=true}
 else{
 player.seek(cuts?.tape(m.time) ?? m.time);soon?.cancel()
 let work=DispatchWorkItem{if let now=(player.edit==nil ? player.marks:player.editMarks).first(where:{$0.id==m.id}),!asking{write(now)}} // unless a second click follows
 soon=work;DispatchQueue.main.asyncAfter(deadline:.now()+min(0.5,NSEvent.doubleClickInterval),execute:work)
 }
 }else{moving=m.id;delta=dx}
 }.frame(width:wide,height:20).position(x:point.center,y:point.y)
 .help(m.label+" · Click to go there and change the text, drag to move, double-click to delete")}
 }
 }.frame(width:width,height:bottom,alignment:.topLeading)
 .ask($asking,"Delete the mark “"+(doomed?.label ?? "")+"”?",[.init(title:"Delete",kind:.grave){if let doomed{player.reviseMark(doomed.id,to:nil)}}])
 .onDisappear{soon?.cancel();if writing != nil{finish()}}
 }
}
