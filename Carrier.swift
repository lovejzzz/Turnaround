import AppKit
import SwiftUI

// What the song lies on in the display. Every style brings the medium that belongs to it; a click turns the frame
// of the banner into the place where one chooses among all twelve of them (see Desk). Each has three looks.
enum Carrier:Int,CaseIterable{
 case record,single,shellac,reel,cassette,minidisc,cd,music,eight,cart,floppy,jukebox
 static let key="carrier" // -1: the one that belongs to the style
 static let skinKey="carrierLooks" // which of the three looks each one has
 var name:String{["LP","45 Single","78 Shellac","Tape Reel","Cassette","MiniDisc","CD","Music Box","8-Track","Game Cartridge","Floppy Disk","Jukebox"][rawValue]}
 static func own(_ skin:Int)->Carrier{
  switch skin{
  case 1:return .jukebox
  case 3:return .minidisc
  case 6:return .single
  case 7:return .music
  case 8:return .reel
  case 9:return .shellac
  case 10:return .cart
  case 11:return .eight
  case 12:return .cd
  case 13:return .cassette
  case 14:return .floppy
  default:return .record
  }
 }
 static func of(_ saved:Int,_ skin:Int)->Carrier{Carrier(rawValue:saved) ?? own(skin)}
 /// The one in the display now.
 static var now:Carrier{let d=UserDefaults.standard;return of(d.object(forKey:key) as? Int ?? -1,CaseStyle(d.object(forKey:"caseHardware") as? Int ?? 3).id)}
 static func numbers(_ s:String)->[Int]{let all=s.split(separator:",").map{min(2,max(0,Int($0) ?? 0))};return (0..<allCases.count).map{all.indices.contains($0) ? all[$0]:0}}
 static func changed(_ s:String,_ c:Carrier,_ n:Int)->String{var all=numbers(s);all[c.rawValue]=n;return all.map(String.init).joined(separator:",")}
 func look(_ s:String)->Look{Look.all[rawValue][Carrier.numbers(s)[rawValue]]}
 var looks:[Look]{Look.all[rawValue]}
}
extension Look{
 static var now:Look{Carrier.now.look(UserDefaults.standard.string(forKey:Carrier.skinKey) ?? "")}
 /// The photograph, measured in the height of the place it lies in.
 var photo:CGSize{
  let c=(Press.shared?.box(self) ?? [-1,-1,1,1]).map{CGFloat($0)},w=c[2]-c[0],h=c[3]-c[1]
  switch way{
  case .juke:return CGSize(width:w/h,height:1)
  case .hubs:return CGSize(width:1.26*w/2,height:1.26*h/2)
  default:if wide{return CGSize(width:1,height:1)};return CGSize(width:w/2,height:h/2) // from -1 to 1 it fills the place
  }
 }
 /// How much room it takes.
 var width:CGFloat{way == .juke ? photo.width:way == .hubs ? 1.26:id>=30 && id<=32 ? 0.84:1}
 /// Where the cover is, and how round its corners are.
 func cover(in r:CGRect)->(CGRect,CGFloat){
  let s=r.height
  if way == .hubs{let h=s*0.83;return (CGRect(x:r.midX-r.width*0.42,y:r.midY-h*0.44,width:r.width*0.84,height:h*0.2),s*0.02)}
  let p=photo,b=Press.shared?.place(self) ?? CGRect(x:0.3,y:0.3,width:0.4,height:0.4)
  let c=CGRect(x:r.midX+(b.minX-0.5)*p.width*s,y:r.midY+(b.minY-0.5)*p.height*s,width:b.width*p.width*s,height:b.height*p.height*s)
  return (c,turns ? c.height/2:1)
 }
}
/// Gets the photographs ready before the window is seen.
func prepareStudioDisc(){let l=Look.now;Press.shared?.ready(l);_=Press.shared?.image(.init(look:l,cover:nil,pixels:196))}

/// A medium that moves, as the graphics processor made it.
struct Glass:NSViewRepresentable{
 let shot:Press.Shot
 final class Pane:NSView{
  private let easel=Press.Easel()
  override init(frame:NSRect){super.init(frame:frame);wantsLayer=true;layerContentsRedrawPolicy = .never;layer?.contentsGravity = .resize;layer?.minificationFilter = .linear}
  required init?(coder:NSCoder){nil}
  override func hitTest(_ p:NSPoint)->NSView?{nil}
  func show(_ s:Press.Shot){
   guard let f=Press.shared?.paint(s,easel) else{return}
   CATransaction.begin();CATransaction.setDisableActions(true);layer?.contents=f;CATransaction.commit()
  }
 }
 func makeNSView(context:Context)->Pane{Pane()}
 func updateNSView(_ v:Pane,context:Context){v.show(shot)}
}
struct Medium:View{
 let look:Look
 let artwork:NSImage?
 var before:NSImage?=nil,fade=1.0
 let size:CGFloat
 var angle=0.0,played=0.0
 var scene:Scene36?=nil
 var body:some View{
  let p=look.photo,h=p.height*size
  Group{
   if Press.shared != nil{Glass(shot:.init(look:look,cover:artwork,before:before,fade:Float(fade),played:played,angle:angle,scene:scene,pixels:Int((h*2).rounded())))}
   else{Circle().fill(Color(hex:0x0b0b0c)).padding(size*0.05)}
  }.frame(width:p.width*size,height:h).frame(width:size*look.width,height:size).shadow(color:.black.opacity(0.85),radius:2,y:1.4)
 }
}
/// Changes the records in the jukebox when another song comes, and lets one cover go over into the next.
final class Changer:ObservableObject{
 private(set) var scene:Scene36? // while it works
 private(set) var cover:NSImage?,before:NSImage?,fade=1.0
 private var slot=0;fileprivate var file:URL?,played=0.0;private var began=0.0,from=0.0,juke=false
 private var timer:Timer?
 private static let rate=24.0,lift=0.45 // photographs in a second; how long the arm takes to go back
 private var live:()->(NSImage?,Double)={(nil,0)}
 private func run(){
  guard timer==nil else{return}
  let t=Timer(timeInterval:1/60,repeats:true){[weak self] t in guard let self else{t.invalidate();return};self.step()}
  timer=t;RunLoop.main.add(t,forMode:.common)
 }
 deinit{timer?.invalidate()}
 private var fading=0.0
 private func step(){
  let now=ProcessInfo.processInfo.systemUptime
  if fade<1{fade=min(1,(now-fading)/0.26);if fade>=1{before=nil}}
  if began>0{work(now-began)}
  objectWillChange.send()
  if fade>=1,began==0{timer?.invalidate();timer=nil}
 }
 private func work(_ t:Double){
  let back=Double(Scene36.out)*2/3/Changer.rate,out=Double(Scene36.out-1)/Changer.rate
  if from>=0,t<Changer.lift{let k=t/Changer.lift,e=k*k*(3-2*k);scene=Scene36.at(from*(1-e),slot:slot);return}
  let a=t-(from>=0 ? Changer.lift+back:0)
  if a<0{scene=Scene36(slot:slot,frame:Float(max(0,-a/back))*Float(Scene36.out-1));return} // the old one goes back
  if !swapped{swapped=true;if from>=0{slot=1-slot};cover=live().0}
  cover=live().0
  if a<out{scene=Scene36(slot:slot,frame:Float(a*Changer.rate).rounded(.down));return} // the new one comes out
  let k=min(1,(a-out)/0.5),e=k*k*(3-2*k)
  scene=Scene36.at(live().1*e,slot:slot)
  if k>=1{scene=nil;began=0}
 }
 private var swapped=false
 var busy:Bool{began>0}
 /// What is to be seen now. `live` gives the cover of the song and its place at any later moment.
 func follow(file new:URL?,image:NSImage?,played p:Double,juke on:Bool,reduced:Bool,live:@escaping()->(NSImage?,Double)){
  self.live=live
  let other=new != file,entered=on && !juke;juke=on
  if !on{began=0;scene=nil}
  if other{
   let first=file==nil;file=new
   if on,!entered,!reduced,new != nil{
    if busy,swapped==false{} // it is still putting the old one away: the newest song is what comes out
    else if busy{ // the record that was on its way out goes back from where it is
     from=0;swapped=false
     let f=Double(scene?.frame ?? Float(Scene36.out-1)),share=max(0,1-f/Double(Scene36.out-1))
     began=ProcessInfo.processInfo.systemUptime-Changer.lift-share*Double(Scene36.out)*2/3/Changer.rate
    }else{from=first ? -1:played;swapped=false;began=ProcessInfo.processInfo.systemUptime}
    run()
   }
  }
  played=p
  if !busy,image !== cover{
   if !on,cover != nil,!reduced{before=cover;fade=0;fading=ProcessInfo.processInfo.systemUptime;run()}
   cover=image
  }
 }
 func pose(_ p:Double)->Scene36{scene ?? .at(p,slot:slot)}
}
/// What goes with the song: only this is drawn again and again, not what lies around it.
private struct Turning:View{
 @ObservedObject var player:Player
 @ObservedObject var head:Head
 @ObservedObject var changer:Changer
 let look:Look,size:CGFloat
 var body:some View{
  let played=player.duration>0 ? min(1,max(0,head.at/player.duration)):0
  Medium(look:look,artwork:changer.cover ?? player.image,before:changer.before,fade:changer.fade,size:size,angle:player.discAngle,played:played,scene:look.way == .juke ? changer.pose(played):nil)
  .onChange(of:head.at){if !changer.busy{changer.note(player.file,played)}}
 }
}
/// The medium in the display. Turned by hand it scratches; in full screen a click opens the choice.
struct Tray:View{
 @ObservedObject var player:Player
 let size:CGFloat,skin:Int
 /// The small window only shows and scratches it.
 let changes:Bool
 @AppStorage(Carrier.key) private var saved = -1
 @AppStorage(Carrier.skinKey) private var skins=""
 @StateObject private var changer=Changer()
 @State private var last=CGPoint.zero
 @State private var down=false
 @State private var held=false
 @Environment(\.accessibilityReduceMotion) private var reduced
 private struct State_:Equatable{let file:URL?,image:ObjectIdentifier?,look:Look}
 private func put(_ c:Carrier){withAnimation(reduced ? nil:.timingCurve(0.3,0,0.2,1,duration:0.42)){saved=c.rawValue}}
 private var played:Double{player.duration>0 ? min(1,max(0,player.at/player.duration)):0}
 private func hand(_ from:CGPoint,_ p:CGPoint,_ ended:Bool,_ side:CGSize){
  let at=CGPoint(x:p.x-(side.width-side.height)/2,y:p.y) // measured from the middle
  if !down,!ended{
   down=true;held=false
   DispatchQueue.main.asyncAfter(deadline:.now()+0.2){DispatchQueue.main.asyncAfter(deadline:.now()+0.03){ // twice, so that a click that waited behind something slow still is a click
    if down,!held{held=true;player.scratch(last,side:side.height,ended:false)}}} // a hand on it stops it
  }
  last=at
  if !held,hypot(p.x-from.x,p.y-from.y)>=3{held=true}
  if held{player.scratch(at,side:side.height,ended:ended)}
  else if ended,down,changes{Desk.shared.show(.medium)}
  if ended{down=false;held=false}
 }
 private func follow(){
  let look=Carrier.of(saved,skin).look(skins)
  changer.follow(file:player.file,image:player.image,played:played,juke:look.way == .juke,reduced:reduced){[weak player] in
   guard let player else{return (nil,0)};return (player.image,player.duration>0 ? min(1,max(0,player.at/player.duration)):0)}
 }
 var body:some View{
  let kind=Carrier.of(saved,skin),look=kind.look(skins)
  ZStack{
   Color.clear.overlay{Turning(player:player,head:player.head,changer:changer,look:look,size:size)} // nothing around it waits for it
   .frame(width:size*look.width,height:size)
   .id(look).transition(.asymmetric(insertion:.offset(y:-size-9),removal:.offset(y:size+9)))
  }.frame(width:size*look.width,height:size)
  .clipShape(Rectangle().inset(by:-4)) // as high as the display
  .overlay{GeometryReader{box in PointerSurface{from,p,ended,_ in hand(from,p,ended,box.size)}.help(kind.name+(changes ? " · Click to change it, drag it to scratch":" · Drag it to scratch"))}}
  .choices(changes ? Carrier.allCases.map{c in Deed(title:c.name,icon:"",on:c==kind){put(c)}}:[])
  .accessibilityElement(children:.ignore).accessibilityLabel("The song is on").accessibilityValue(kind.name+", "+look.name).accessibilityAddTraits(changes ? .isButton:[]).accessibilityAction{if changes{Desk.shared.show(.medium)}}
  .onAppear{Press.shared?.ready(look);follow()}
  .onChange(of:State_(file:player.file,image:player.image.map(ObjectIdentifier.init),look:look)){a,b in if a.look != b.look{Press.shared?.ready(b.look)};follow()}
 }
}
extension Changer{
 /// How far the needle has come, for the moment it is lifted.
 func note(_ f:URL?,_ p:Double){if f==file{played=p}}
}
extension Color{
 func mixed(_ other:Color,_ part:Double)->Color{
  guard let a=NSColor(self).usingColorSpace(.sRGB),let b=NSColor(other).usingColorSpace(.sRGB) else{return self}
  let k=CGFloat(part);return Color(.sRGB,red:a.redComponent+(b.redComponent-a.redComponent)*k,green:a.greenComponent+(b.greenComponent-a.greenComponent)*k,blue:a.blueComponent+(b.blueComponent-a.blueComponent)*k)
 }
}
