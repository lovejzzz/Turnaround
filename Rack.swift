import AppKit
import AVFoundation
import SwiftUI

// The three boards of the wide window: volume, transpose and speed. A board is a photograph of a modelled thing, and so is
// every state of every part of it: the knob at each percent, the needle at each place, a key that is lit or held down. They
// were taken from the same place in the same light, so a part drops into the board without a seam, with its true shadow.
// One file holds a board: what it looks like, where its parts are, what shows what, and where one takes hold of it.

/// The place of a board. What is saved for it is a style, or -1 for a plate that covers it.
enum Slot:String,CaseIterable,Identifiable{
 case volume="v",transpose="t",speed="s"
 var id:String{rawValue}
 static let blank = -1
 var key:String{self == .volume ? "volumeHardware":self == .transpose ? "transposeHardware":"speedHardware"}
 var part:String{self == .volume ? "volume":self == .transpose ? "transpose":"speed"}
 var name:String{self == .volume ? "Volume":self == .transpose ? "Transpose":"Speed"}
 /// How wide it is modelled, in mm, and in points. All are 70 mm, 106 points high.
 var mm:CGFloat{self == .volume ? 142.6:self == .transpose ? 219.1:176}
 var width:CGFloat{self == .volume ? 216:self == .transpose ? 332:265}
 static let height:CGFloat=106
 var saved:Int{UserDefaults.standard.object(forKey:key) as? Int ?? 3}
 /// There are boards for twelve styles; the four that cannot be chosen any more wear the one that comes nearest.
 static func near(_ style:Int)->Int{[0:3,2:3,4:10,5:12][style] ?? min(15,max(1,style))}
 /// The panels of before were two. What was chosen for them goes on.
 static func moveIn(){
  let d=UserDefaults.standard
  for (s,old) in [(Slot.volume,"mixerHardware"),(.transpose,"mixerHardware"),(.speed,"titaniumHardware")] where d.object(forKey:s.key)==nil{
   if let k=d.object(forKey:old) as? Int{d.set(near(k),forKey:s.key)}
  }
 }
}

/// A board as it is on the disk: how long the description is, the description, the pictures.
final class Board{
 struct Zone:Decodable{let n,g,s:String,r:[Int],round:Bool,f:[[Int]],c:[Int]?,cut:[CGFloat]?}
 struct Hit:Decodable{let k,a:String,r:[CGFloat],m:[[Double]]}
 struct Free:Decodable{let n,s:String,p,o:[CGFloat],m:[[Double]],clip:[CGFloat],f:[Int]}
 struct Head:Decodable{let base:[Int],zones:[Zone]?,hits:[Hit]?,cells:[[Double]]?,trace:[CGFloat]?,free:[Free]?}
 let head:Head,name:String
 private let data:Data,start:Int
 private let kept=NSCache<NSNumber,CGImage>()
 private static var open=[String:Board]()
 private init?(_ name:String){
  guard let u=Bundle.main.url(forResource:name,withExtension:"board",subdirectory:"boards"),let d=try? Data(contentsOf:u,options:.mappedIfSafe),d.count>4 else{return nil}
  let n=d.withUnsafeBytes{Int($0.loadUnaligned(as:UInt32.self))}
  guard d.count>4+n,let h=try? JSONDecoder().decode(Head.self,from:d.subdata(in:4..<4+n)) else{return nil}
  self.name=name;head=h;data=d;start=4+n;kept.totalCostLimit=24<<20
 }
 static func of(_ slot:Slot,_ kind:Int,case skin:Int)->Board?{
  let name=kind==Slot.blank ? "\(Slot.near(skin))b\(slot.rawValue)":"\(Slot.near(kind))\(slot.rawValue)"
  if let b=open[name]{return b}
  let b=Board(name);if open.count>8{open=[:]};open[name]=b;return b
 }
 /// A picture of a part. Its edge is let out softly over three pixels, as the light of a neighbour may reach over it.
 func image(_ at:[Int],soft:Bool=false)->CGImage?{
  let key=NSNumber(value:at[0]);if let im=kept.object(forKey:key){return im}
  guard let s=CGImageSourceCreateWithData(data.subdata(in:start+at[0]..<start+at[0]+at[1]) as CFData,nil),let raw=CGImageSourceCreateImageAtIndex(s,0,[kCGImageSourceShouldCacheImmediately:true] as CFDictionary) else{return nil}
  let w=raw.width,h=raw.height
  guard let c=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedFirst.rawValue|CGBitmapInfo.byteOrder32Little.rawValue) else{return raw}
  c.draw(raw,in:CGRect(x:0,y:0,width:w,height:h))
  if soft,w>12,h>12{
   let p=c.data!.assumingMemoryBound(to:UInt8.self)
   func fade(_ x:Int,_ y:Int,_ e:Int){let i=(y*w+x)*4;for k in 0..<4{p[i+k]=UInt8((Int(p[i+k])*(2*e+1)+3)/6)}}
   for e in 0..<3{for x in e..<w-e{fade(x,e,e);fade(x,h-1-e,e)};for y in e+1..<h-1-e{fade(e,y,e);fade(w-1-e,y,e)}}
  }
  guard let im=c.makeImage() else{return raw}
  kept.setObject(im,forKey:key,cost:w*h*4);return im
 }
 lazy var base:CGImage?=image(head.base)
 /// The head of one of the four screws, cut out of the board. They are 4.6 mm from the sides on every one.
 func screw(_ slot:Slot,_ i:Int)->CGImage?{
  let r=Screw.radius,c=Screw.place(slot,i);return base?.cropping(to:CGRect(x:(c.x-r)*2,y:(c.y-r)*2,width:4*r,height:4*r))
 }
}

/// Listens to what goes out to the loudspeaker: how loud it is, in all and in thirteen bands, and its shape for the scope.
/// It is asked by the system while the sound is made, so it only counts, and waits for nothing.
final class Ear{
 static let bands=13,scope=2048
 private final class Work{
  let level=UnsafeMutablePointer<Float>.allocate(capacity:2+Ear.bands),wave=UnsafeMutablePointer<Float>.allocate(capacity:Ear.scope)
  let a=UnsafeMutablePointer<Float>.allocate(capacity:3*Ear.bands),z=UnsafeMutablePointer<Float>.allocate(capacity:2*Ear.bands)
  var at=0,hz=0.0,beat=0
  init(){level.initialize(repeating:0,count:2+Ear.bands);wave.initialize(repeating:0,count:Ear.scope);a.initialize(repeating:0,count:3*Ear.bands);z.initialize(repeating:0,count:2*Ear.bands)}
  func tune(_ hz:Double){
   self.hz=hz
   for b in 0..<Ear.bands{ // band passes from 60 Hz to 11 kHz, 0.63 of an octave apart
    let f=min(hz*0.45,60*pow(2,Double(b)*0.627)),w=2 * .pi*f/hz,q=2.2,al=sin(w)/(2*q),n=1+al
    a[b*3]=Float(al/n);a[b*3+1]=Float(-2*cos(w)/n);a[b*3+2]=Float((1-al)/n)
   }
  }
  func hear(_ list:UnsafeMutableAudioBufferListPointer,_ frames:Int){
   guard frames>0,let l=list.first?.mData?.assumingMemoryBound(to:Float.self) else{return}
   let step=Int(list[0].mNumberChannels),r=step>1 ? l+1:(list.count>1 ? list[1].mData?.assumingMemoryBound(to:Float.self) ?? l:l)
   let fall=Float(exp(-Double(frames)/(max(8000,hz)*0.06))) // squares, over some 60 ms
   var sl:Float=0,sr:Float=0
   for i in 0..<frames{let x=l[i*step],y=r[i*step];sl+=x*x;sr+=y*y;wave[at]=(x+y)*0.5;at=(at+1)&(Ear.scope-1)}
   let n=Float(frames);level[0]=max(level[0]*fall,0)+(1-fall)*sl/n;level[1]=level[1]*fall+(1-fall)*sr/n
   for b in 0..<Ear.bands{
    let g=a[b*3],a1=a[b*3+1],a2=a[b*3+2];var u=z[b*2],v=z[b*2+1],s:Float=0
    for i in 0..<frames{let x=(l[i*step]+r[i*step])*0.5,y=g*x+u;u=v-a1*y;v = -g*x-a2*y;s+=y*y}
    if !u.isFinite || !v.isFinite{u=0;v=0;s=0}
    z[b*2]=u;z[b*2+1]=v;level[2+b]=level[2+b]*fall+(1-fall)*s/n
   }
   beat&+=1
  }
 }
 private let work=Work(),unit:AudioUnit
 private var on=false
 init?(_ engine:AVAudioEngine){guard let u=engine.outputNode.audioUnit else{return nil};unit=u}
 private static let call:AURenderCallback={ref,flags,_,bus,frames,list in
  guard flags.pointee.contains(.unitRenderAction_PostRender),bus==0,let list else{return noErr}
  Unmanaged<Work>.fromOpaque(ref).takeUnretainedValue().hear(UnsafeMutableAudioBufferListPointer(list),Int(frames));return noErr
 }
 /// Only while something shows it.
 func listen(_ yes:Bool,hz:Double){
  if yes,hz>0,hz != work.hz{work.tune(hz)}
  guard yes != on else{return}
  on=yes;let ref=Unmanaged.passUnretained(work).toOpaque()
  if yes{AudioUnitAddRenderNotify(unit,Ear.call,ref)}else{AudioUnitRemoveRenderNotify(unit,Ear.call,ref)}
 }
 var beat:Int{work.beat}
 /// How loud it is, 1 being full scale: left, right, and the bands.
 func now()->(Float,Float,[Float]){(sqrt(max(0,work.level[0])),sqrt(max(0,work.level[1])),(0..<Ear.bands).map{sqrt(max(0,work.level[2+$0]))})}
 /// The last moment of the sound, from where it goes up through the middle.
 func shape(_ n:Int)->[Float]{
  let all=Ear.scope,e=work.at;func v(_ back:Int)->Float{work.wave[(e-back+2*all)&(all-1)]}
  var s=n+400;while s>n+1,!(v(s)<=0 && v(s-1)>0){s-=1}
  return (0..<n).map{v(s-$0)}
 }
}

/// What a board shows.
struct Shown:Equatable{
 var volume=100,muted=false,semitones=0,speed=100,playing=false,duration=0.0
}
/// Draws a board. What moves goes there by itself, at the pace of the screen, and only as long as something moves.
final class BoardFace:NSView{
 weak var player:Player?
 private(set) var slot=Slot.volume,board:Board?
 private var shown=Shown()
 var held=Set<String>(){didSet{if held != oldValue{wake()}}} // keys that are down
 var lean=0.0{didSet{if lean != oldValue{wake()}}}           // the key that only jumps up or down
 private struct Part{let z:Board.Zone,box:CALayer,face:CALayer,mask:CAShapeLayer?;var at = -1}
 private struct Hand{let f:Board.Free,layer:CALayer}
 private var parts=[Part](),hands=[Hand](),trace=[CAShapeLayer]()
 private var link:CADisplayLink?,last=0.0
 // where everything is now, on its way to where it should be
 private var volume=100.0,volumeD=100.0,semi=0.0,speed=100.0,flips=[String:Double](),swing=0.0,seconds=0.0,hubs=[0.0,0.0],level=[String:Double](),bands=[Double](repeating:0,count:Ear.bands)
 private var reduced:Bool{NSWorkspace.shared.accessibilityDisplayShouldReduceMotion}
 override var isFlipped:Bool{false}
 override func hitTest(_ p:NSPoint)->NSView?{nil}
 override init(frame:NSRect){super.init(frame:frame);wantsLayer=true;layer?.masksToBounds=true;layer?.cornerRadius=3.3}
 required init?(coder:NSCoder){nil}
 func set(_ slot:Slot,_ b:Board?,_ s:Shown,_ p:Player){
  player=p
  if b !== board || slot != self.slot{self.slot=slot;board=b;shown=s;settle();make();tick(0);wake()}
  else if s != shown{shown=s;wake()}
 }
 /// Everything at its place at once.
 private func settle(){
  volume=Double(shown.volume);volumeD=shown.muted ? 0:volume;semi=Double(shown.semitones);speed=Double(shown.speed)
  for a in ["mute","shift","practice","nudge"]{flips[a]=goal(a)};level=[:];swing=0
 }
 private func goal(_ a:String)->Double{
  switch a{case "mute":return shown.muted ? -1:1;case "shift":return shown.semitones != 0 ? 1:-1;case "practice":return shown.speed != 100 ? 1:-1;default:return lean}
 }
 private func rect(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat)->CGRect{CGRect(x:x,y:Slot.height-y-h,width:w,height:h)}
 private func make(){
  CATransaction.begin();CATransaction.setDisableActions(true);defer{CATransaction.commit()}
  layer?.sublayers?.forEach{$0.removeFromSuperlayer()};parts=[];hands=[];trace=[]
  guard let board,let root=layer else{return}
  let base=CALayer();base.frame=CGRect(x:0,y:0,width:slot.width,height:Slot.height);base.contents=board.base;base.minificationFilter = .trilinear;root.addSublayer(base)
  for z in board.head.zones ?? []{
   let r=z.r.map{CGFloat($0)/2},box=CALayer(),face=CALayer();box.frame=rect(r[0],r[1],r[2],r[3])
   if z.round{box.masksToBounds=true;box.cornerRadius=r[2]/2}
   if let c=z.cut{ // figures that lean: the picture ends halfway to the next one, along the same slant
    let m=CAShapeLayer(),p=CGMutablePath(),h=box.bounds.height,x=box.bounds.midX,s=c[1]*h/2
    p.addLines(between:[CGPoint(x:x-c[0]-s,y:0),CGPoint(x:x+c[0]-s,y:0),CGPoint(x:x+c[0]+s,y:h),CGPoint(x:x-c[0]+s,y:h)]);p.closeSubpath()
    m.frame=box.bounds;m.path=p;m.contentsScale=2;box.mask=m
   }
   var mask:CAShapeLayer?
   if z.g=="onoff",z.f.count>1{ // dark below, lit above: some of its lights, or all as strong as they shall be
    box.contents=board.image(z.f[0],soft:true);face.contents=board.image(z.f[1],soft:true)
    if z.s=="bands"{let m=CAShapeLayer();m.frame=box.bounds;m.fillColor=CGColor(gray:0,alpha:1);face.mask=m;mask=m}else{face.opacity=0}
   }else if let c=z.c{box.contents=board.image(c,soft:true)}
   face.frame=box.bounds;box.addSublayer(face);root.addSublayer(box);parts.append(Part(z:z,box:box,face:face,mask:mask))
  }
  for f in board.head.free ?? []{
   let window=CALayer(),l=CALayer(),k=f.clip;window.frame=rect(k[0],k[1],k[2],k[3]);window.masksToBounds=true;window.cornerRadius=k[4]
   l.contents=board.image(f.f);l.minificationFilter = .trilinear
   l.anchorPoint=CGPoint(x:-f.o[0]/f.o[2],y:1+f.o[1]/f.o[3]);l.bounds=CGRect(x:0,y:0,width:f.o[2],height:f.o[3])
   l.position=CGPoint(x:f.p[0]-k[0],y:Slot.height-f.p[1]-window.frame.minY)
   l.shadowColor=CGColor(gray:0,alpha:1);l.shadowOpacity=0.42;l.shadowRadius=1.1;l.shadowOffset=CGSize(width:1,height:-1.9)
   window.addSublayer(l);root.addSublayer(window);hands.append(Hand(f:f,layer:l))
  }
  if let t=board.head.trace{
   let r=t[2]*0.965,screen=CALayer();screen.frame=CGRect(x:t[0]-r,y:Slot.height-t[1]-r,width:2*r,height:2*r);screen.masksToBounds=true;screen.cornerRadius=r
   for (w,c,o) in [(4.2,0x1fae62,0.16),(1.9,0x32e085,0.5),(0.8,0xb8ffd6,0.95)] as [(CGFloat,Int,Float)]{
    let l=CAShapeLayer();l.frame=screen.bounds;l.fillColor=nil;l.strokeColor=NSColor(Color(hex:c)).cgColor;l.lineWidth=w;l.opacity=o;l.lineJoin = .round;screen.addSublayer(l);trace.append(l)
   }
   root.addSublayer(screen)
  }
 }
 private var listens:Bool{board?.head.trace != nil || (board?.head.zones ?? []).contains{["lvl","onoff"].contains($0.g)}}
 private var lives:Bool{listens || !hands.isEmpty || (board?.head.zones ?? []).contains{["sec","spin","ring","hub","prog"].contains($0.g)}}
 override func viewDidMoveToWindow(){super.viewDidMoveToWindow();if window==nil{link?.invalidate();link=nil;player?.hears(self,false)}else{wake()}}
 func wake(){
  guard window != nil else{return}
  if reduced{tick(1);if !(lives && shown.playing){return}}
  if link==nil{
   last=CACurrentMediaTime();let l=displayLink(target:self,selector:#selector(beat));l.preferredFrameRateRange=CAFrameRateRange(minimum:30,maximum:120,preferred:60);l.add(to:.main,forMode:.common);link=l
  }
 }
 @objc private func beat(){
  let now=CACurrentMediaTime(),dt=min(0.1,now-last);last=now
  if player?.head.seen==false{return} // behind other windows
  if !tick(dt),!(shown.playing && lives){link?.invalidate();link=nil;player?.hears(self,false)}
 }
 /// One step; whether something is still under way.
 @discardableResult private func tick(_ dt:Double)->Bool{
  guard let board else{return false}
  var going=false
  func chase(_ v:inout Double,_ to:Double,_ time:Double,_ close:Double){ // goes there fast and comes to rest
   if dt>=1 || reduced{v=to;return};v+=(to-v)*(1-exp(-dt/time));if abs(to-v)<close{v=to}else{going=true}
  }
  chase(&volume,Double(shown.volume),0.045,0.3);chase(&volumeD,shown.muted ? 0:Double(shown.volume),0.07,0.3)
  chase(&semi,Double(shown.semitones),0.05,0.05);chase(&speed,Double(shown.speed),0.055,0.2)
  for a in ["mute","shift","practice","nudge"]{var v=flips[a] ?? goal(a);chase(&v,goal(a),0.03,0.08);flips[a]=v}
  let at=player?.at ?? 0,hears=listens && shown.playing;player?.hears(self,hears)
  if listens{
   let now=hears ? player?.ear?.now():nil
   func ease(_ k:String,_ to:Double,_ up:Double,_ down:Double){var v=level[k] ?? 0;chase(&v,min(1,max(0,to)),to>v ? up:down,0.004);level[k]=v}
   func loud(_ v:Float,_ floor:Double=48,_ top:Double=6)->Double{v<=0 ? 0:(20*log10(Double(v))+floor)/(floor-top)}
   let l=Double(now?.0 ?? 0),r=Double(now?.1 ?? 0),both=sqrt((l*l+r*r)/2)
   ease("vu",both/0.25*0.72,0.09,0.11);ease("lvlL",l/0.25*0.72,0.09,0.11);ease("lvlR",r/0.25*0.72,0.09,0.11) // a needle has weight
   ease("lvl",loud(Float(both),42,8),0.025,0.12)
   let b=now?.2 ?? [Float](repeating:0,count:Ear.bands)
   for i in bands.indices{let to=min(1,max(0,loud(b[i],58-Double(i)*0.2,16)));chase(&bands[i],to,to>bands[i] ? 0.02:0.13,0.004)}
   let least=shown.muted || shown.volume==0 ? 0:1/60.0 // a neon tube that is on glows at its foot; without any volume it is dark
   for (i,r) in [(0,9...12),(1,4...8),(2,0...3)]{
    let x=r.map{loud(b[$0],58-Double($0)*0.2,16)}.max() ?? 0 // the louder, the slower it grows, so a loud recording does not hold it at its end
    ease("tone\(i)",least==0 ? 0:max(least,x<0.5 ? x:0.5+0.48*tanh((x-0.5)/0.6)),0.02,0.14)
   }
  }
  let turns=shown.playing && dt<1 ? dt*Double(shown.speed)/100:0,part=shown.duration>0 ? min(1,max(0,at/shown.duration)):0
  hubs[0]+=turns*47.6/sqrt(289-189*part);hubs[1]+=turns*47.6/sqrt(100+189*part) // the tape runs at 4.76 cm a second, so a full reel turns slower
  CATransaction.begin();CATransaction.setDisableActions(true)
  for k in parts.indices{
   let z=parts[k].z
   if z.g=="onoff"{
    if z.s=="bands"{lights(parts[k])}else{parts[k].face.opacity=Float(level[z.s] ?? 0)}
    continue
   }
   let i=min(z.f.count-1,max(0,frame(z,at,part)));guard i != parts[k].at else{continue}
   parts[k].at=i;let f=z.f[i],face=parts[k].face
   if f.count<2{face.contents=nil;continue} // as it is without
   face.contents=board.image(f,soft:!z.round)
   if f.count>5{face.frame=CGRect(x:CGFloat(f[2])/2,y:CGFloat(z.r[3]-f[3]-f[5])/2,width:CGFloat(f[4])/2,height:CGFloat(f[5])/2)}
  }
  if !hands.isEmpty{
   var s=swing;chase(&s,shown.playing && !reduced ? 1:0,0.35,0.01);swing=s
   for h in hands{
    if h.f.s=="speed"{h.layer.setAffineTransform(CGAffineTransform(rotationAngle:-Board.along(h.f.m,speed) * .pi/180));continue}
    let a=22*swing*sin(at * .pi/0.6) * .pi/180
    var t=CGAffineTransform(rotationAngle:-a)
    if h.f.s=="swingweight"{t=t.translatedBy(x:0,y:Board.along(h.f.m,speed)*Double(slot.width/slot.mm))}
    h.layer.setAffineTransform(t)
   }
  }
  if let r=board.head.trace?[2]{draw(r,hears)}
  CATransaction.commit()
  return going
 }
 private func frame(_ z:Board.Zone,_ at:Double,_ part:Double)->Int{
  func whole(_ v:Double,_ n:Int)->Int{let u=v-floor(v);return Int((u*Double(n)).rounded())%n}
  let n=z.f.count
  switch z.g{
  case "vol":return Int(volume.rounded())
  case "volD":return Int(volumeD.rounded())
  case "speed":return Int(speed.rounded())-10
  case "semi":return Int(((semi+12)*4).rounded())
  case "semi25":return shown.semitones+12
  case "lvl":
   var v=(level[(z.n=="vu") ? "vu":z.s] ?? 0)*Double(n-1)
   if z.s.hasPrefix("tone"),shown.playing,!reduced,v>3{let t=CACurrentMediaTime(),k=Double(z.s.last?.wholeNumberValue ?? 0);v+=0.45*sin(t*31+k*2.1)+0.35*sin(t*47+k*4.7)} // the end of the glow is never quite still
   return Int(v.rounded())
  case "key":return (held.contains(z.s) ? 1:0)+(lit(z.s) ? 2:0)
  case "flip":return Int((((flips[z.s] ?? 0)+1)*4).rounded())
  case "digit":
   let i=Int(z.s.dropFirst()) ?? 0
   return slot == .speed ? [shown.speed/100,shown.speed/10%10,shown.speed%10][i]:[abs(shown.semitones)/10,abs(shown.semitones)%10][i]
  case "sign":return shown.semitones>0 ? 1:shown.semitones<0 ? 2:0
  case "roll": // like the counter of a car: a drum takes the next one along when it goes from 9 to 0
   let i=Int(z.s.dropFirst()) ?? 0,one=speed.truncatingRemainder(dividingBy:10),ten=(speed/10).rounded(.down).truncatingRemainder(dividingBy:10),v:Double
   if i==2{v=one}else if i==1{v=ten+max(0,one-9)}else{v=(speed/100).rounded(.down)+(ten==9 ? max(0,one-9):0)}
   return Int((v*6).rounded())%n
  case "sec":return whole(at/60,n)
  case "spin":return whole((player?.discAngle ?? 0)/30,n)
  case "ring":return whole(at/2,n)
  case "hub":return whole(hubs[z.s=="hubL" ? 0:1]/(.pi/3),n)
  case "prog":return Int((part*Double(n-1)).rounded())
  default:return 0
  }
 }
 /// Which keys have their light on: the one that says what is the case.
 private func lit(_ a:String)->Bool{
  if a=="mute"{return shown.muted}
  if a.hasPrefix("speed="){return Int(a.dropFirst(6))==shown.speed}
  if a.hasPrefix("semi="){return Int(a.dropFirst(5))==shown.semitones}
  return false
 }
 private func lights(_ p:Part){
  let path=CGMutablePath(),z=p.z.r.map{CGFloat($0)/2},cells=board?.head.cells ?? [],few=cells.contains{$0[4]>0.01 && $0[4]<0.05} ? 13:cells.contains{$0[4]>0.05 && $0[4]<0.1} ? 13:6
  for c in cells{
   let i=Int((c[4]*Double(few-1)).rounded()),v=few==13 ? bands[i]:max(bands[min(12,i*2)],bands[min(12,i*2+1)])
   if v*11>(c[5]*10).rounded()+0.35{path.addRect(CGRect(x:c[0]-z[0],y:z[3]-(c[1]-z[1])-c[3],width:c[2],height:c[3]))}
  }
  p.mask?.path=path
 }
 private func draw(_ r:CGFloat,_ hears:Bool){
  let n=420,v=hears ? player?.ear?.shape(n):nil,path=CGMutablePath(),q=r*0.965
  if let v{
   for i in 0..<n{let p=CGPoint(x:CGFloat(i)/CGFloat(n-1)*2*q,y:q+min(0.82,max(-0.82,CGFloat(v[i])*1.5))*q);if i==0{path.move(to:p)}else{path.addLine(to:p)}}
  }else{path.move(to:CGPoint(x:0,y:q));path.addLine(to:CGPoint(x:2*q,y:q))}
  for l in trace{l.path=path}
 }
 deinit{link?.invalidate()}
}
extension Board{
 /// The value that belongs to another one, from a row of pairs; the ends go no further.
 static func along(_ m:[[Double]],_ v:Double)->Double{
  guard var a=m.first else{return 0};if v<=a[0]{return a[1]}
  for b in m.dropFirst(){if v<=b[0]{return a[1]+(b[1]-a[1])*(v-a[0])/(b[0]-a[0])};a=b}
  return a[1]
 }
 static func back(_ m:[[Double]],_ v:Double)->Double{
  let r=m.map{[$0[1],$0[0]]};return along(r.first![0]<r.last![0] ? r:r.reversed(),v)
 }
}
private struct Face:NSViewRepresentable{
 let slot:Slot,board:Board?,shown:Shown,player:Player,face:BoardFace
 func makeNSView(context:Context)->BoardFace{face}
 func updateNSView(_ v:BoardFace,context:Context){v.set(slot,board,shown,player)}
}
/// A board on the player: what it shows, and what one can take hold of.
struct BoardView:View{
 @ObservedObject var p:Player
 let slot:Slot
 @AppStorage private var kind:Int
 @Environment(\.caseID) private var skin
 @State private var face=BoardFace(frame:.zero)
 init(p:Player,slot:Slot){self.p=p;self.slot=slot;_kind=AppStorage(wrappedValue:3,slot.key)}
 var body:some View{
  let b=Board.of(slot,kind,case:skin)
  ZStack(alignment:.topLeading){
   Face(slot:slot,board:b,shown:Shown(volume:p.volume,muted:p.muted,semitones:p.semitones,speed:p.speed,playing:p.isPlaying,duration:p.duration),player:p,face:face).frame(width:slot.width,height:Slot.height)
   .clipShape(RoundedRectangle(cornerRadius:3.3)).shadow(color:.black.opacity(0.6),radius:4,y:3)
   ForEach(Array((b?.head.hits ?? []).enumerated()),id:\.offset){_,h in Grip(p:p,hit:h,face:face,fixed:fixed(h,b)).frame(width:h.r[2],height:h.r[3]).offset(x:h.r[0],y:h.r[1])}.id(b?.name)
   if kind==Slot.blank{Color.clear.frame(width:1,height:1).accessibilityElement().accessibilityLabel("\(slot.name): blank plate")}
  }.frame(width:slot.width,height:Slot.height).modifier(Screws(slot:slot,board:b))
 }
 /// A dial with a printed scale goes to where one points; a knob only turns along with the hand.
 private func fixed(_ h:Board.Hit,_ b:Board?)->Bool{
  let c=CGPoint(x:h.r[0]+h.r[2]/2,y:h.r[1]+h.r[3]/2)
  return h.k=="turn" && !(b?.head.zones ?? []).contains{$0.n=="knob" && hypot(CGFloat($0.r[0])/2+CGFloat($0.r[2])/4-c.x,CGFloat($0.r[1])/2+CGFloat($0.r[3])/4-c.y)<6}
 }
}
/// One place of a board one can take hold of.
private struct Grip:View{
 @ObservedObject var p:Player
 let hit:Board.Hit,face:BoardFace,fixed:Bool
 @State private var base:Double?      // the value when it was taken hold of
 @State private var angle=0.0
 @State private var last:Double?
 @State private var shift=0.0
 @State private var rim=false
 @State private var moved=false
 @State private var way:Axis?
 @State private var again:Timer?
 private var a:String{hit.a}
 private var what:String{a.hasPrefix("vol") || a=="mute" ? "vol":a.hasPrefix("semi") || a=="shift" || a=="nudge" ? "semi":"speed"}
 private var value:Double{what=="vol" ? Double(p.volume):what=="semi" ? Double(p.semitones):Double(p.speed)}
 private var range:ClosedRange<Double>{what=="vol" ? 0...100:what=="semi" ? -12...12:10...200}
 private func put(_ v:Double){
  let n=Int(min(range.upperBound,max(range.lowerBound,v)).rounded())
  switch what{case "vol":if n != p.volume || p.muted{p.setVolume(n)};case "semi":if n != p.semitones{p.transpose(n)};default:if n != p.speed{p.rate(n)}}
 }
 private var fine:Bool{NSEvent.modifierFlags.contains(.shift)}
 private func done(){base=nil;last=nil;way=nil;moved=false;again?.invalidate();again=nil}
 private func hand(_ from:CGPoint,_ at:CGPoint,_ ended:Bool,_ clicks:Int){
  let w=hit.r[2],h=hit.r[3],dx=at.x-from.x,up=from.y-at.y
  if !moved{moved=hypot(dx,up)>3}
  switch hit.k{
  case "key":
   if base==nil,!ended{
    base=value;face.held.insert(a);press()
    if a.contains("+") || a.contains("-") && !a.contains("="){hold{press()}}
   }
   if ended{face.held.remove(a);done()}
  case "flip" where a=="nudge":
   if base==nil,!ended{let s=from.y<h/2 ? 1:-1;base=value;face.lean=Double(s);p.transpose(p.semitones+s);hold{p.transpose(p.semitones+s)}}
   if ended{face.lean=0;done()}
  case "flip":
   if ended{ // a click turns it over, and so does a pull to the other side
    let on=a=="mute" ? !p.muted:a=="shift" ? p.semitones != 0:p.speed != 100
    if abs(up)<6 || (up>0) != on{act(a)};done()
   }
  case "num":
   if clicks>=2,!moved{if ended{put(what=="semi" ? 0:100);done()};return}
   if base==nil{base=value};if way==nil,moved{way=abs(dx)>abs(up) ? .horizontal:.vertical}
   if let way,let base{put(base+Double(way == .horizontal ? dx:up)*(what=="semi" ? 0.1:0.5)*(fine ? 0.2:1))}
   if ended{done()}
  case "tape": // the band itself is pulled
   if clicks>=2,!moved{if ended{put(0);done()};return}
   if base==nil{base=value}
   if moved,let base{put(base-Double(dx)/hit.m[0][0])}else if ended{put(value+((Double(at.x-w/2))/hit.m[0][0]).rounded())}
   if ended{done()}
  case "slide":
   if clicks>=2,!moved{if ended{put(what=="semi" ? 0:100);done()};return}
   let x=Double(w>h ? at.x+hit.r[0]:at.y+hit.r[1]),x0=Double(w>h ? from.x+hit.r[0]:from.y+hit.r[1])
   if base==nil{base=value;let cap=Board.along(hit.m,value);shift=abs(x0-cap)<11 ? x0-cap:0}
   if shift==0 || moved{put(Board.back(hit.m,x-shift))}
   if ended{done()}
  default: // turn
   if clicks>=2,!moved,!fixed{if ended{put(what=="semi" ? 0:100);done()};return}
   let o=CGPoint(x:at.x-w/2,y:at.y-h/2),q=CGPoint(x:from.x-w/2,y:from.y-h/2)
   if fixed{ // the hand of a dial goes where the finger is
    guard hypot(o.x,o.y)>w*0.12 else{if ended{done()};return}
    var d=atan2(o.x,-o.y)*180/Double.pi;let lo=hit.m.first![1],hi=hit.m.last![1]
    if hi<lo{d = -d;put(Board.back(hit.m.map{[$0[0],-$0[1]]},d))}else{put(Board.back(hit.m,d))}
    if ended{done()};return
   }
   if base==nil{base=value;rim = !fine && hypot(q.x,q.y)>w*0.28;angle=Board.along(hit.m,value);last=atan2(q.y,q.x)}
   guard moved,let base else{if ended{done()};return}
   if rim{
    let now=atan2(o.y,o.x);if hypot(o.x,o.y)<5{last=nil}else{
     let d=now-(last ?? now);last=now;angle=min(hit.m.last![1],max(hit.m.first![1],angle+atan2(sin(d),cos(d))*180/Double.pi));put(Board.back(hit.m,angle))
    }
   }else{put(base+Double(abs(dx)>abs(up) ? dx:up)*(what=="semi" ? 0.12:what=="vol" ? 0.6:1)*(fine ? 0.2:1))}
   if ended{done()}
  }
 }
 private func hold(_ go:@escaping()->Void){
  again?.invalidate()
  let t=Timer(fire:Date(timeIntervalSinceNow:0.42),interval:0.12,repeats:true){t in if NSEvent.pressedMouseButtons&1==0{t.invalidate()}else{go()}}
  RunLoop.main.add(t,forMode:.common);again=t
 }
 private func press(){act(a)}
 private func act(_ a:String){
  switch a{
  case "mute":p.muted.toggle()
  case "shift":p.shiftOnOff()
  case "practice":p.practiceOnOff()
  case "speed+5":p.rate(p.speed+(fine ? 1:5))
  case "speed-5":p.rate(p.speed-(fine ? 1:5))
  case "semi+1":p.transpose(p.semitones+1)
  case "semi-1":p.transpose(p.semitones-1)
  default:if let n=a.split(separator:"=").last.flatMap({Int($0)}){put(Double(n))}
  }
 }
 private var said:String{what=="vol" ? "\(p.volume)%":what=="semi" ? "\(p.semitones) semitone"+(abs(p.semitones)==1 ? "":"s"):"\(p.speed)%"}
 private var label:String{
  switch a{
  case "mute":return p.muted ? "Sound on":"Mute";case "shift":return p.semitones != 0 ? "Back to the original key":"Transpose as before";case "practice":return p.speed != 100 ? "Back to the original speed":"The speed of before"
  case "nudge":return "Up or down a semitone";case "speed+5":return "5% faster";case "speed-5":return "5% slower";case "semi+1":return "Up a semitone";case "semi-1":return "Down a semitone"
  case "vol":return "Volume";case "semi":return "Transpose";case "speed":return "Speed";case "semi=0":return "Original key"
  default:return a.hasPrefix("speed=") ? "\(a.dropFirst(6))% speed":"Transpose by \(a.dropFirst(5))"
  }
 }
 private var help:String{
  switch hit.k{
  case "key":return a.hasPrefix("speed+") || a.hasPrefix("speed-") ? label+" · ⇧ for 1%":label
  case "flip":return a=="nudge" ? "Click above for a semitone up, below for one down":label
  case "num":return "Drag to change it · Hold ⇧ for fine control"
  case "tape":return "Drag to transpose · Double-click for the original key"
  case "slide":return "Drag to change it · Double-click for "+(what=="semi" ? "the original key":"100%")
  default:return fixed ? "Point at the scale":"Turn the rim or drag the center · Hold ⇧ for fine control · Double-click for "+(what=="semi" ? "the original key":"100%")
  }
 }
 var body:some View{
  let set=["turn","slide","tape"].contains(hit.k)
  PointerSurface(cursor:hit.k=="num" ? .openHand:set ? nil:.pointingHand){hand($0,$1,$2,$3)}.help(help)
  .accessibilityElement().accessibilityLabel(label).accessibilityValue(set || a=="nudge" ? said:"").accessibilityAddTraits(set || a=="nudge" ? []:.isButton)
  .accessibilityAdjustableAction{put(value+($0 == .increment ? 1:-1)*(what=="semi" ? 1:5))}
  .accessibilityAction{if hit.k=="key" || hit.k=="flip" && a != "nudge"{act(a)}}
  .accessibilityHidden(hit.k=="num") // what is beside it says it
  .onDisappear{again?.invalidate();face.held.remove(a)}
 }
}
