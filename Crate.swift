import AppKit
import SwiftUI

// In full screen two frames turn into the place where one chooses. The frame of the banner is where the medium is chosen, the
// frame of the library where the three panels and the style of everything are. The glass that is there anyway grows over what is
// below it, a tip comes out of its edge at the thing that is being changed, and then the choice comes in. What is chosen is on
// the player at once. In the small window only the style can be chosen; there the glass of the banner grows over the deck.
final class Desk:ObservableObject{
 enum Topic:Equatable{case medium,panel(Slot),style}
 static let shared=Desk()
 @Published private(set) var topic:Topic?   // what the frame shows, also while it closes
 @Published private(set) var open=false
 @Published private(set) var inside=false   // whether the choice itself is there
 /// The style that came to the front of the drum. The player puts it on when the drum has come to rest: to dress everything takes a moment, and the drum must not wait.
 @Published private(set) var wish:Int?
 private var dress:DispatchWorkItem?
 private(set) var p=0.0                     // 0: the frame as it always is, 1: all glass
 private(set) var q=1.0                     // how much of the choice is to be seen: it goes before the glass does
 private var clock:Timer?,last=0.0,before=[String:Any?]()
 private static let kept=[Carrier.key,Carrier.skinKey,"caseHardware","film","panelsTogether"]+Slot.allCases.map(\.key)
 private var after:Topic?,reel:Int? // what is to open next, and the film that ran before
 var reduced:Bool{NSWorkspace.shared.accessibilityDisplayShouldReduceMotion}
 func show(_ t:Topic){
  if open{if topic != t{close(true);if t == .style{after=t}};return}
  after=nil;reel=Showcase.shown?.current?.number
  let d=UserDefaults.standard;before=Dictionary(uniqueKeysWithValues:Desk.kept.map{($0,d.object(forKey:$0))})
  if topic != nil,topic != t{p=0;inside=false}
  topic=t;open=true;run()
 }
 /// From one panel to the other; the tip goes along.
 func turn(_ s:Slot){if case .panel=topic,open{topic = .panel(s)}}
 func wish(_ i:Int){
  guard open else{return}
  dress?.cancel();wish=i
  if reduced{wear()}else{let w=DispatchWorkItem{[weak self] in self?.wear()};dress=w;DispatchQueue.main.asyncAfter(deadline:.now()+0.5,execute:w)}
 }
 private func wear(){dress?.cancel();dress=nil;if let i=wish{wish=nil;if i != UserDefaults.standard.object(forKey:"caseHardware") as? Int ?? 3{Wardrobe.wear(i)}}}
 /// Done keeps what was chosen, Cancel brings back what was there.
 func close(_ keep:Bool){
  guard open else{return}
  open=false
  if keep{wear()}else{
   dress?.cancel();dress=nil;wish=nil
   if topic == .style,let reel,reel != Showcase.shown?.current?.number{NotificationCenter.default.post(name:.styleFilmChosen,object:reel)}
   withAnimation(reduced ? nil:.timingCurve(0.3,0,0.2,1,duration:0.42)){for (k,v) in before{if let v{UserDefaults.standard.set(v,forKey:k)}else{UserDefaults.standard.removeObject(forKey:k)}}}
  }
  before=[:]
  run()
 }
 /// At once, before the window changes its size.
 func leave(){
  clock?.invalidate();clock=nil;p=0;q=1;after=nil
  if open{open=false;before=[:];wear()};if inside{inside=false};if topic != nil{topic=nil}
 }
 private func run(){
  if reduced{p=open ? 1:0;q=1;if !open{inside=false};arrive();return}
  guard clock==nil else{return}
  last=ProcessInfo.processInfo.systemUptime
  let t=Timer(timeInterval:1/120,repeats:true){[weak self] t in guard let self else{t.invalidate();return};self.step()}
  clock=t;RunLoop.main.add(t,forMode:.common)
 }
 private func step(){
  let now=ProcessInfo.processInfo.systemUptime,dt=min(0.08,now-last);last=now
  if open{p=min(1,p+dt/0.56);if p>0.3,!inside{inside=true;q=1};q=min(1,q+dt/0.14)}
  else if inside{q=max(0,q-dt/0.14);if q==0{inside=false}} // first the choice goes, then the glass
  else{p=max(0,p-dt/0.42)}
  objectWillChange.send()
  if p==(open ? 1:0),!open || q==1{clock?.invalidate();clock=nil;arrive()}
 }
 private func arrive(){if open{inside=true}else{topic=nil;if let after{show(after)}}}
 /// How far one part of the movement has come.
 func part(_ a:Double,_ b:Double)->CGFloat{let x=min(1,max(0,(p-a)/(b-a)));return CGFloat(x*x*(3-2*x))}
}

/// The outline of the glass, with the tip that points at what is changed: at its lower edge, or at its upper one.
struct Pane:Shape{
 var box:CGRect,tip:CGFloat,out:CGFloat // where the tip is, and how far it has come out
 var up=false
 var animatableData:CGFloat{get{tip}set{tip=newValue}}
 func path(in _:CGRect)->Path{
  let r:CGFloat=4,w:CGFloat=38,x0=box.minX,x1=box.maxX,y0=box.minY,y1=box.maxY,n=(up ? min(33,y0-1):33)*out
  var p=Path()
  p.move(to:CGPoint(x:x0+r,y:y0))
  if up,n>0.05{
   let t=min(x1-8,max(x0+w+r,tip)),room=x1-t // beside the corner the tip has only one slope, and runs into the side
   p.addLine(to:CGPoint(x:t-w,y:y0));p.addCurve(to:CGPoint(x:t,y:y0-n),control1:CGPoint(x:t-w+15,y:y0),control2:CGPoint(x:t-14,y:y0-n))
   if room>=w+r{
    p.addCurve(to:CGPoint(x:t+w,y:y0),control1:CGPoint(x:t+14,y:y0-n),control2:CGPoint(x:t+w-15,y:y0))
    p.addLine(to:CGPoint(x:x1-r,y:y0));p.addQuadCurve(to:CGPoint(x:x1,y:y0+r),control:CGPoint(x:x1,y:y0))
   }else{p.addCurve(to:CGPoint(x:x1,y:y0+r),control1:CGPoint(x:t+room*0.75,y:y0-n),control2:CGPoint(x:x1,y:y0-n*0.55))}
  }else{p.addLine(to:CGPoint(x:x1-r,y:y0));p.addQuadCurve(to:CGPoint(x:x1,y:y0+r),control:CGPoint(x:x1,y:y0))}
  p.addLine(to:CGPoint(x:x1,y:y1-r));p.addQuadCurve(to:CGPoint(x:x1-r,y:y1),control:CGPoint(x:x1,y:y1))
  if !up,n>0.05{
   let t=min(x1-w-r,max(x0+w+r,tip))
   p.addLine(to:CGPoint(x:t+w,y:y1));p.addCurve(to:CGPoint(x:t,y:y1+n),control1:CGPoint(x:t+w-15,y:y1),control2:CGPoint(x:t+14,y:y1+n))
   p.addCurve(to:CGPoint(x:t-w,y:y1),control1:CGPoint(x:t-14,y:y1+n),control2:CGPoint(x:t-w+15,y:y1))
  }
  p.addLine(to:CGPoint(x:x0+r,y:y1));p.addQuadCurve(to:CGPoint(x:x0,y:y1-r),control:CGPoint(x:x0,y:y1))
  p.addLine(to:CGPoint(x:x0,y:y0+r));p.addQuadCurve(to:CGPoint(x:x0+r,y:y0),control:CGPoint(x:x0,y:y0));p.closeSubpath();return p
 }
}

/// Lies over the whole window and is there only while one chooses.
struct DeskView:View{
 @ObservedObject var player:Player
 let parts:[String:Anchor<CGRect>]
 var wide=true
 @ObservedObject private var desk=Desk.shared
 @State private var keys:Any?
 @Environment(\.caseID) private var skin
 private func frames(_ geo:GeometryProxy)->(CGRect,CGRect,CGFloat)?{
  func at(_ n:String)->CGRect?{parts[n].map{geo[$0]}}
  switch desk.topic{
  case .medium:
   guard let a=at("banner"),let all=at("source"),let on=at("record") else{return nil}
   return (a,CGRect(x:a.minX,y:a.minY,width:a.width,height:all.maxY-12-a.minY),on.midX)
  case .panel(let slot):
   guard let a=at("list"),let all=at("shelf"),let on=at(slot.part) else{return nil}
   return (a,all.insetBy(dx:12,dy:12),on.midX)
  case .style where wide: // the button is in the bar above, 26 points from its end
   guard let a=at("list"),let all=at("shelf") else{return nil}
   return (a,all.insetBy(dx:12,dy:12),geo.size.width-26)
  case .style:
   guard let a=at("banner"),let deck=at("deck"),let shelf=at("shelf") else{return nil}
   return (a,CGRect(x:a.minX,y:a.minY,width:a.width,height:min(shelf.maxY-12,max(deck.maxY-10,a.minY+430))-a.minY),geo.size.width-26)
  case nil:return nil
  }
 }
 var body:some View{
  GeometryReader{geo in
   if let (from,to,x)=frames(geo){
    let style=CaseStyle(skin),hall=desk.topic == .style ? [Color(hex:0x46290f),Color(hex:0x20140b),Color(hex:0x0b0807)]:style.hall // the cabinet has its own light
    let g=desk.part(0,0.62),t=desk.part(0.45,1),dark=desk.part(0,0.55)
    let box=CGRect(x:from.minX+(to.minX-from.minX)*g,y:from.minY+(to.minY-from.minY)*g,width:from.width+(to.width-from.width)*g,height:from.height+(to.height-from.height)*g),pane=Pane(box:box,tip:x,out:t,up:desk.topic == .style)
    ZStack(alignment:.topLeading){
     Color.black.opacity(0.001).onTapGesture{desk.close(true)}.allowsHitTesting(desk.open).accessibilityHidden(true) // beside the frame: done
     ZStack(alignment:.topLeading){
      // what lay below the glass goes out faster than the glass gets dark
      Rectangle().fill(hall[2]).opacity(Double(desk.part(0,0.22))).mask{Rectangle().overlay(alignment:.topLeading){Rectangle().frame(width:from.width,height:from.height).offset(x:from.minX,y:from.minY).blendMode(.destinationOut)}.compositingGroup()}
      RadialGradient(stops:[.init(color:hall[0],location:0),.init(color:hall[1],location:0.5),.init(color:hall[2],location:1)],center:.center,startRadius:0,endRadius:430)
       .frame(width:2600,height:2600).scaleEffect(x:1,y:330/430).position(x:to.minX+to.width*0.636,y:to.minY+to.height*0.497).opacity(Double(dark))
      if desk.inside{
       // everything is laid out for the frame of a 14 inch screen, and grows or shrinks with it
       let k=min(1.6,to.height/(wide ? 380:430),to.width/(desk.topic == .medium ? 802:wide ? 624:470)),room=CGSize(width:to.width/k,height:to.height/k)
       Group{switch desk.topic{case .medium:MediumChoice(player:player,skin:skin,size:room,zoom:k);case .style:StyleChoice(skin:skin,size:room,wide:wide);case .panel(let slot):PanelChoice(skin:skin,size:room,slot:slot);case nil:EmptyView()}}
       .frame(width:room.width,height:room.height).scaleEffect(k,anchor:.topLeading).frame(width:to.width,height:to.height,alignment:.topLeading).offset(x:to.minX,y:to.minY)
       .opacity(desk.q).transition(.identity)
      }
     }.frame(width:geo.size.width,height:geo.size.height,alignment:.topLeading).contentShape(pane).clipShape(pane).allowsHitTesting(desk.open)
     pane.stroke(.black.opacity(0.55),lineWidth:4).allowsHitTesting(false)
     pane.stroke(style.sheen.opacity(0.52),lineWidth:1.2).allowsHitTesting(false)
    }
    .animation(desk.reduced ? nil:.timingCurve(0.22,0.75,0.2,1,duration:0.4),value:x)
    .onAppear{
     NSApp.keyWindow?.makeFirstResponder(nil)
     guard keys==nil else{return}
     keys=NSEvent.addLocalMonitorForEvents(matching:.keyDown){e in
      guard desk.open,e.modifierFlags.intersection([.command,.option,.control]).isEmpty else{return e}
      switch e.keyCode{case 53:desk.close(false);case 36,76:desk.close(true);default:return e};return nil
     }
    }
    .onDisappear{if let keys{NSEvent.removeMonitor(keys)};keys=nil}
    .accessibilityElement(children:.contain).accessibilityLabel(desk.topic == .medium ? "Choose a medium":desk.topic == .style ? "Choose the style":"Choose the panels").accessibilityAddTraits(.isModal)
   }
  }.environment(\.colorScheme,.dark)
 }
}

/// Lets the choice come in piece by piece.
private struct Entrance:ViewModifier{
 let from:CGSize,wait:Double
 @State private var on=false
 func body(content:Content)->some View{
  content.opacity(on ? 1:0).offset(on ? .zero:from)
  .onAppear{if Desk.shared.reduced{on=true}else{withAnimation(.timingCurve(0.22,0.75,0.2,1,duration:0.34).delay(wait)){on=true}}}
 }
}
struct DeskKeys:View{
 @Environment(\.caseID) private var skin
 var both=false,share:(()->Void)?
 var body:some View{
  HStack(spacing:8){
   if let share{
    Button(action:share){Word("USE FOR ALL").fixedSize()}
    .buttonStyle(LitKey(on:both,skin:skin,size:10.5,height:29)).help(both ? "On: the three panels change together":"Off: each panel has its own style")
    .accessibilityLabel("Use for All").accessibilityValue(both ? "On":"Off").accessibilityAddTraits(.isToggle).padding(.trailing,7)
   }
   Button{Desk.shared.close(false)}label:{Word("CANCEL").fixedSize()}.buttonStyle(LitKey(on:false,skin:skin,size:10.5,height:29,lamp:false)).accessibilityLabel("Cancel").help("Back to what it was  (Esc)")
   Button{Desk.shared.close(true)}label:{Word("DONE")}.buttonStyle(GlowKey()).accessibilityLabel("Done").help("Keep it  (Return)")
  }.modifier(Entrance(from:CGSize(width:0,height:-10),wait:0))
 }
}
private struct DeskName:View{
 let name:String,at:Int
 var all=12
 @Environment(\.caseID) private var skin
 var body:some View{
  VStack(alignment:.leading,spacing:1){
   Text(name).font(.system(size:20,weight:.semibold)).foregroundStyle(CaseStyle(skin).text).lineLimit(1)
   Text("\(at+1) of \(all)").font(.system(size:12)).foregroundStyle(CaseStyle(skin).text.opacity(0.62))
  }.contentTransition(.identity).modifier(Entrance(from:CGSize(width:-22,height:0),wait:0)).accessibilityElement(children:.combine)
 }
}
/// A button with a picture at the left side of the frame.
private struct DeskRow<Picture:View>:View{
 let name:String,on:Bool,glow:Color,wait:Double,act:()->Void
 @ViewBuilder let picture:Picture
 @State private var over=false
 var body:some View{
  Button(action:act){
   picture.frame(width:180,height:88)
   .background(.black.opacity(on ? 0.62:over ? 0.56:0.4),in:RoundedRectangle(cornerRadius:4)).overlay(GlassEdge())
   .overlay{if on{RoundedRectangle(cornerRadius:4).strokeBorder(glow,lineWidth:1).shadow(color:glow.opacity(0.4),radius:3)}}.contentShape(Rectangle())
  }.buttonStyle(.plain).onHover{over=$0}.accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected:[])
  .modifier(Entrance(from:CGSize(width:-22,height:0),wait:wait))
 }
}

/// Where the row of things stands. It glides from one to the next, and everything in it follows from that one number.
private final class Slide:ObservableObject{
 private(set) var at:Double
 private(set) var goal:Int
 private var from=0.0,start=0.0,long=0.46,clock:Timer?
 init(_ i:Int){at=Double(i);goal=i}
 func go(_ i:Int){
  guard i != goal else{return}
  goal=i
  if Desk.shared.reduced{at=Double(i);objectWillChange.send();return}
  from=at;start=ProcessInfo.processInfo.systemUptime;long=min(0.8,0.46+0.05*max(0,abs(Double(i)-at)-1))
  guard clock==nil else{return}
  let t=Timer(timeInterval:1/120,repeats:true){[weak self] t in guard let self else{t.invalidate();return};self.step()}
  clock=t;RunLoop.main.add(t,forMode:.common)
 }
 deinit{clock?.invalidate()}
 private func step(){
  let u=min(1,(ProcessInfo.processInfo.systemUptime-start)/long),v=1-u
  at=from+(Double(goal)-from)*(1-v*v*v*(1+0.6*u)) // quick to set off, long to come to rest
  if u>=1{at=Double(goal);clock?.invalidate();clock=nil}
  objectWillChange.send()
 }
 var still:Bool{at==Double(goal)}
}
/// A value between those at 0, 1, 2, 3 places from the front.
private func along(_ d:Double,_ v:[Double])->CGFloat{
 let q=min(Double(v.count-1),abs(d)),k=min(v.count-2,Int(q));return CGFloat(v[k]+(v[k+1]-v[k])*(q-Double(k)))
}
/// A swipe or the wheel over the frame, as steps.
final class Swipe{
 private var monitor:Any?,sum:CGFloat=0,last=0.0
 weak var view:NSView?
 func begin(_ upright:Bool,_ go:@escaping(Int)->Void){
  guard monitor==nil else{return}
  monitor=NSEvent.addLocalMonitorForEvents(matching:.scrollWheel){[weak self] e in
   guard let self,let v=self.view,e.window===v.window,v.bounds.contains(v.convert(e.locationInWindow,from:nil)) else{return e}
   if !e.momentumPhase.isEmpty{return nil} // a swipe goes as far as the fingers go, not further
   if e.phase == .began || e.timestamp-self.last>0.25{self.sum=0}
   self.last=e.timestamp
   let x=e.scrollingDeltaX,y=e.scrollingDeltaY,d=upright || abs(y)>abs(x) ? y:x
   self.sum+=e.hasPreciseScrollingDeltas ? d:d*20
   if abs(self.sum)>42{let s=self.sum>0 ? -1:1;self.sum=0;go(s)}
   return nil
  }
 }
 func end(){if let monitor{NSEvent.removeMonitor(monitor)};monitor=nil}
}
struct Spot_:NSViewRepresentable{
 let swipe:Swipe
 func makeNSView(context:Context)->NSView{let v=NSView();swipe.view=v;return v}
 func updateNSView(_ v:NSView,context:Context){swipe.view=v}
}
struct Arrows:ViewModifier{
 let go:(UInt16)->Bool
 @State private var keys:Any?
 func body(content:Content)->some View{
  content.onAppear{if keys==nil{keys=NSEvent.addLocalMonitorForEvents(matching:.keyDown){e in Desk.shared.open && e.modifierFlags.intersection([.command,.option,.control]).isEmpty && go(e.keyCode) ? nil:e}}}
  .onDisappear{if let keys{NSEvent.removeMonitor(keys)};keys=nil}
 }
}

// MARK: the medium

/// The photographs of the media on their way round, made beside the main thread before they are needed.
private final class Turner:ObservableObject{
 private var made=[String:CGImage](),asked=Set<String>(),cover:ObjectIdentifier?
 private let line=DispatchQueue(label:"turner",qos:.userInitiated)
 private var alive=true
 private func name(_ l:Look,_ n:Int)->String{"\(l.id) \(n)"}
 /// All that can be seen soon: the wanted ones stay, the others go.
 func want(_ looks:[(Look,ClosedRange<Int>)],_ image:NSImage?){
  let c=image.map(ObjectIdentifier.init);var old=[String:CGImage]()
  if c != cover{old=made;cover=c;asked=[]} // another song: the old covers stay until the new ones are there
  var all=Set<String>(),new=[(Look,Int)]()
  for (l,r) in looks{for n in r.sorted(by:{abs($0-11)<abs($1-11)}){let k=name(l,n);if all.insert(k).inserted,!asked.contains(k){new.append((l,n))}}}
  made=(old.isEmpty ? made:old).filter{all.contains($0.key)};asked=asked.intersection(all)
  guard !new.isEmpty else{return}
  for (l,n) in new{asked.insert(name(l,n))}
  // what stands still is seen first
  for some in [new.filter{$0.1==11 || $0.1==0 || $0.1==22},new.filter{![0,11,22].contains($0.1)}] where !some.isEmpty{
   line.async{[weak self] in
    guard self?.alive==true else{return}
    Press.aside?.turned(some,image){l,n,im in DispatchQueue.main.async{guard let self,self.cover==c else{return};self.made[self.name(l,n)]=im;if n==11 || n==0 || n==22{self.objectWillChange.send()}}}
   }
  }
 }
 /// The small photographs of what may come next, so that the display has them at once.
 func warm(_ looks:[Look],_ played:Double,_ angle:Double){
  line.async{[weak self] in for l in looks{guard self?.alive==true else{return};autoreleasepool{_=Press.aside?.image(.init(look:l,cover:nil,played:played,angle:angle,pixels:196))}}}
 }
 func end(){alive=false;made=[:]}
 func picture(_ l:Look,_ n:Int)->CGImage?{
  if let im=made[name(l,n)]{return im}
  for k in 1...3{for m in [n-k,n+k] where (0...22).contains(m){if let im=made[name(l,m)]{return im}}}
  return nil
 }
}
extension Look{
 /// The place the photographs of the way round are measured in: 2.4 for the media, 2 for the jukeboxes.
 var span:CGFloat{way == .juke ? 2:2.4}
}
/// The medium that is chosen, as it plays.
private struct Playing:View{
 @ObservedObject var player:Player
 @ObservedObject var head:Head
 let look:Look,side:CGFloat,zoom:CGFloat
 @State private var zero:Double?
 @State private var began=ProcessInfo.processInfo.systemUptime
 @State private var on=false
 @State private var calm=false
 var body:some View{
  TimelineView(.animation(minimumInterval:1/60,paused:calm)){_ in picture} // without a song it still has to find its place
  .frame(width:side,height:side).opacity(on ? 1:0)
  .onAppear{
   zero=player.discAngle;began=ProcessInfo.processInfo.systemUptime;Press.shared?.ready(look,large:true);withAnimation(Desk.shared.reduced ? nil:.easeOut(duration:0.14)){on=true}
   DispatchQueue.main.asyncAfter(deadline:.now()+0.9){calm=true}
  }
 }
 private var picture:some View{
  let box=(Press.shared?.box(look) ?? [-1,-1,1,1]).map{CGFloat($0)},unit=side/look.span,h=(box[3]-box[1])*unit
  // it takes over from the picture that stood still: from there it turns, and the tape or the arm goes to its place in the song
  let u=min(1,max(0,(ProcessInfo.processInfo.systemUptime-began-0.1)/0.7)),e=u*u*(3-2*u),real=player.duration>0 ? min(1,max(0,player.at/player.duration)):0
  return Group{
   if Press.shared != nil{
    Glass(shot:.init(look:look,cover:player.image,played:0.3+(real-0.3)*(Desk.shared.reduced ? 1:e),angle:player.discAngle-(zero ?? player.discAngle),pixels:Int((h*2*zoom).rounded()))).frame(width:(box[2]-box[0])*unit,height:h).offset(x:(box[0]+box[2])/2*unit,y:-(box[1]+box[3])/2*unit)
   }
  }.frame(width:side,height:side)
 }
}
private struct MediumChoice:View{
 @ObservedObject var player:Player
 let skin:Int,size:CGSize,zoom:CGFloat
 @AppStorage(Carrier.key) private var saved = -1
 @AppStorage(Carrier.skinKey) private var skins=""
 @StateObject private var slide=Slide(Carrier.now.rawValue)
 @StateObject private var turner=Turner()
 @State private var swipe=Swipe()
 @State private var start:Int?
 @State private var on=false
 private static let big:CGFloat=356
 private var kind:Carrier{Carrier.of(saved,skin)}
 private var mid:CGPoint{CGPoint(x:(216+size.width)/2,y:size.height/2+6)}
 private func go(_ k:Int){ // the keys and the wheel come from outside of the view, so what is saved counts
  let k=min(Carrier.allCases.count-1,max(0,k));guard k != Carrier.now.rawValue else{return}
  withAnimation(Desk.shared.reduced ? nil:.timingCurve(0.3,0,0.2,1,duration:0.42)){saved=k}
 }
 private func prepare(){
  let k=kind.rawValue;var all=[(Look,ClosedRange<Int>)]()
  for l in Carrier.allCases[k].looks{all.append((l,l==kind.look(skins) ? 0...22:11...11))}
  for d in [-1,1,-2,2,-3,3]{if let c=Carrier(rawValue:k+d){all.append((c.look(skins),abs(d)==1 ? 0...22:d<0 ? 0...11:11...22))}}
  turner.want(all,player.image)
  turner.warm(all.filter{l in Carrier.allCases[k].looks.contains(l.0) || l.1==0...22}.map(\.0),player.duration>0 ? player.at/player.duration:0,player.discAngle)
 }
 private func card(_ c:Carrier)->some View{
  let look=c.look(skins),d=Double(c.rawValue)-slide.at,q=abs(d),s=CGFloat(d<0 ? -1:1),front=c.rawValue==slide.goal && slide.still
  let juke=look.way == .juke,wide=look.id==29,far:Double=juke ? 14:wide ? 6:0
  let x=mid.x+s*along(q,[0,200+far,juke ? 264:266,316]),k=along(q,[1,0.49,juke ? 0.30:0.40,0.3])*(juke ? 1-0.2*min(1,q):wide ? 0.88:1)
  let n=min(22,max(0,Int((11+min(1,max(-1,d))*11).rounded())))
  let im=turner.picture(look,n)
  return ZStack{
   if let im{Image(decorative:im,scale:1.5).resizable().interpolation(.high).frame(width:Self.fit(look,n).width,height:Self.fit(look,n).height).offset(Self.fit(look,n).offset)}
   if front{Playing(player:player,head:player.head,look:look,side:Self.big,zoom:zoom).id(look).transition(.identity)}
  }.frame(width:Self.big,height:Self.big).compositingGroup()
  .brightness(-0.0).colorMultiply(Color(white:Double(along(q,[1,0.95,0.62,0.4]))))
  .shadow(color:.black.opacity(0.6*max(0,1-q)),radius:14,y:12)
  .scaleEffect(k).opacity(on && (im != nil || front) ? Double(along(q,[1,1,1,0])):0).animation(Desk.shared.reduced ? nil:.easeOut(duration:0.16),value:im != nil)
  .position(x:on ? x:mid.x,y:mid.y+(on ? 0:40)).zIndex(30-q)
 }
 /// The front is a photograph of the front pack, with its own measures.
 private static func fit(_ l:Look,_ n:Int)->(width:CGFloat,height:CGFloat,offset:CGSize){
  guard n==11 else{return (big,big,.zero)}
  let b=(Press.shared?.box(l) ?? [-1,-1,1,1]).map{CGFloat($0)},u=big/l.span
  return ((b[2]-b[0])*u,(b[3]-b[1])*u,CGSize(width:(b[0]+b[2])/2*u,height:-(b[1]+b[3])/2*u))
 }
 private func hand(_ from:CGPoint,_ p:CGPoint,_ ended:Bool){
  if start==nil{guard !ended else{return};start=kind.rawValue}
  let dx=p.x-from.x
  if abs(dx)>=24{go((start ?? 0)-(dx>0 ? 1:-1)*(1+Int((abs(dx)-24)/90)))}
  else if ended{ // a click takes the one that was clicked
   let x=p.x+200-mid.x
   if abs(x)>150{go(kind.rawValue+(x<0 ? -1:1)*(abs(x)>238 ? 2:1))}
  }
  if ended{start=nil}
 }
 var body:some View{
  let kind=kind,look=kind.look(skins),glow=CaseStyle(skin).glow
  ZStack(alignment:.topLeading){
   ZStack{ForEach(Carrier.allCases.filter{abs(Double($0.rawValue)-slide.at)<3},id:\.self){card($0)}}.frame(width:size.width,height:size.height).allowsHitTesting(false)
   PointerSurface(shapes:{p in let x=p.x+200-mid.x;return abs(x)>150 && kind.rawValue+(x<0 ? -1:1)*(abs(x)>238 ? 2:1)>=0 && kind.rawValue+(x<0 ? -1:1)*(abs(x)>238 ? 2:1)<12 ? .pointingHand:nil}){from,p,ended,_ in hand(from,p,ended)}
   .frame(width:size.width-200,height:size.height).offset(x:200).background(Spot_(swipe:swipe))
   .accessibilityElement().accessibilityLabel("Medium").accessibilityValue(kind.name).accessibilityAdjustableAction{go(kind.rawValue+($0 == .increment ? 1:-1))}
   DeskName(name:kind.name,at:kind.rawValue).transaction(value:kind){$0.animation=nil}.offset(x:20,y:16)
   VStack(spacing:9){
    ForEach(Array(kind.looks.enumerated()),id:\.offset){i,l in
     DeskRow(name:l.name,on:l==look,glow:glow,wait:0.05*Double(i+1),act:{
      guard l != look else{return}
      withAnimation(Desk.shared.reduced ? nil:.timingCurve(0.3,0,0.2,1,duration:0.42)){skins=Carrier.changed(skins,kind,i)}
     }){
      HStack(spacing:8){
       ZStack{if let im=turner.picture(l,11){let f=Self.fit(l,11),k=82/Self.big;Image(decorative:im,scale:1).resizable().interpolation(.high).frame(width:f.width*k,height:f.height*k).offset(x:f.offset.width*k,y:f.offset.height*k)}}.frame(width:82,height:82)
       Text(l.name).font(.system(size:12,weight:.semibold)).foregroundStyle(l==look ? glow:CaseStyle(skin).text).lineLimit(l.name.contains(" ") ? 2:1).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
       Spacer(minLength:4)
      }.padding(.leading,3)
     }
    }
   }.transaction(value:kind){$0.animation=nil}.offset(x:20,y:76)
   DeskKeys().frame(width:size.width-20,alignment:.trailing).offset(y:14)
  }.frame(width:size.width,height:size.height,alignment:.topLeading)
  .modifier(Arrows{k in switch k{case 123:go(Carrier.now.rawValue-1);case 124:go(Carrier.now.rawValue+1);default:return false};return true})
  .onAppear{prepare();swipe.begin(false){go(Carrier.now.rawValue+$0)};if Desk.shared.reduced{on=true}else{withAnimation(.timingCurve(0.22,0.75,0.2,1,duration:0.46)){on=true}}}
  .onDisappear{swipe.end();turner.end();Pack.clearLarge();Pack.clear(but:Look.now)}
  .onChange(of:kind){slide.go(kind.rawValue);prepare()}
  .onChange(of:skins){prepare()}
  .onChange(of:player.image.map(ObjectIdentifier.init)){prepare()}
 }
}

// MARK: the panels and the style

/// What the panels are shown as in the choice: modules with knobs, screws, glass and the boards behind.
/// Like the media they are photographs of modelled things. Lengths are in mm.
extension Slot{
 /// Points for a millimetre.
 static let unit:CGFloat=1.761
 /// Half of the height one can click on.
 static let half:CGFloat=62
 /// How far those beside the front stand away from it, and how large they are.
 static let step:CGFloat=110,small=0.87
 /// The angle at a place in the row, as the photographs were taken: 0 is the front, -1 the one above.
 static func angle(_ d:Double)->Double{(7+d*(d>0 ? 51:57)) * .pi/180}
 /// The plate that covers a place is made of what the case is made of. The panels begin with p, for the sides of the media are called t and a number.
 func photo(_ kind:Int)->String{kind==Slot.blank ? "b\(rawValue)\(Slot.near(UserDefaults.standard.object(forKey:"caseHardware") as? Int ?? 3))":"p"+rawValue+String(kind)}
 static let turns=20 // photographs to each side, 16 of them to the next place
}
/// The photographs of the modules, made beside the main thread before they are needed.
final class Plates:ObservableObject{
 struct Print{let image:CGImage,crop:CGRect} // crop: which part of the thing's plane it shows, y down
 static let kinds=Array(catalogue.prefix(12))+[Slot.blank]
 private var made=[String:[Int:Print]](),asked=[String:Set<Int>]()
 private let line=DispatchQueue(label:"plates",qos:.userInitiated)
 private let door=NSLock();private var alive=true,turn=0 // read from the other thread
 private func current(_ n:Int?)->Bool{door.lock();defer{door.unlock()};return alive && (n==nil || n==turn)}
 /// Photograph 100 is the large one of the front; the others are numbered by their place.
 static let front=100
 /// The one that is chosen and those one may go to next.
 func want(_ m:Slot,_ i:Int,also:[(Slot,Int)]=[]){
  let all=Plates.kinds,T=Slot.turns;var first=[(String,Int)](),rest=[(String,Int)](),names=Set<String>()
  func add(_ m:Slot,_ k:Int,_ a:[Int],_ b:[Int]){let n=m.photo(k);names.insert(n);first+=a.map{(n,$0)};rest+=b.map{(n,$0)}}
  add(m,all[i],[Plates.front],Array(-T...T))
  if i>0{add(m,all[i-1],[-16],[Plates.front]+Array(-T...0))};if i+1<all.count{add(m,all[i+1],[16],[Plates.front]+Array(0...T))}
  if i>1{add(m,all[i-2],[],[-16,-T])};if i+2<all.count{add(m,all[i+2],[],[16,T])}
  for (m,k) in also{add(m,k,[Plates.front],[])}
  made=made.filter{names.contains($0.key)};asked=asked.filter{names.contains($0.key)}
  for (n,want) in Dictionary(grouping:first+rest,by:{$0.0}){let w=Set(want.map(\.1));made[n]=made[n]?.filter{w.contains($0.key)};asked[n]=asked[n]?.intersection(w)}
  door.lock();turn+=1;let now=turn;door.unlock()
  for some in [first,rest]{
   var new=[(String,Int)]();for (n,i) in some where made[n]?[i]==nil && !new.contains(where:{$0==(n,i)}){new.append((n,i))}
   guard !new.isEmpty else{continue}
   line.async{[weak self] in
    guard self?.current(nil)==true else{return}
    DispatchQueue.concurrentPerform(iterations:new.count){j in autoreleasepool{
     let (n,i)=new[j];guard self?.current(now)==true,let p=Press.aside?.plate(n,i==Plates.front ? 0:1+Slot.turns+i) else{return}
     DispatchQueue.main.async{guard let self,self.current(now) else{return};self.made[n,default:[:]][i]=p;if i==Plates.front || abs(i)==16{self.objectWillChange.send()}}
    }}
   }
  }
 }
 func end(){door.lock();alive=false;door.unlock();made=[:]}
 func front(_ m:Slot,_ kind:Int)->Print?{made[m.photo(kind)]?[Plates.front]}
 /// The one nearest to a place, and which place it was taken at.
 func at(_ m:Slot,_ kind:Int,_ d:Double,_ still:Bool)->(Print,Double)?{
  guard let all=made[m.photo(kind)],!all.isEmpty else{return nil}
  if still || all.count==1,let p=all[Plates.front]{return (p,0)}
  let x=min(Double(Slot.turns),max(-Double(Slot.turns),d*16));var best:(Int,Print)?
  for (i,p) in all{let i=i==Plates.front ? 0:i;if best==nil || abs(Double(i)-x)<abs(Double(best!.0)-x){best=(i,p)}}
  return best.map{($0.1,Double($0.0)/16)}
 }
}
/// One photograph where it belongs: around the middle of the panel.
private struct PlateImage:View{
 let print:Plates.Print,unit:CGFloat
 var body:some View{
  let c=print.crop;Image(decorative:print.image,scale:1).resizable().interpolation(.high).frame(width:c.width*unit,height:c.height*unit).offset(x:c.midX*unit,y:c.midY*unit)
 }
}
private struct PanelChoice:View{
 let skin:Int,size:CGSize,slot:Slot
 @AppStorage(Slot.volume.key) private var volume=3
 @AppStorage(Slot.transpose.key) private var transpose=3
 @AppStorage(Slot.speed.key) private var speed=3
 @AppStorage("panelsTogether") private var all=false // what is chosen for one panel goes for the others too
 @ObservedObject private var desk=Desk.shared
 @StateObject private var plates=Plates()
 private func kind(_ s:Slot)->Int{s == .volume ? volume:s == .transpose ? transpose:speed}
 private func put(_ k:Int,_ s:Slot){switch s{case .volume:volume=k;case .transpose:transpose=k;case .speed:speed=k}}
 /// The keys and the wheel hold on to the view they began with, so the switch is read from where it is saved.
 private func pick(_ k:Int,_ s:Slot){for x in Slot.allCases where x==s || UserDefaults.standard.bool(forKey:"panelsTogether"){put(k,x)}}
 private func prepare(){plates.want(slot,Drum.place(kind(slot)),also:Slot.allCases.map{($0,kind($0))})}
 var body:some View{
  let slot=slot,glow=CaseStyle(skin).glow,k=kind(slot)
  ZStack(alignment:.topLeading){
   Drum(plates:plates,slot:slot,size:CGSize(width:size.width-200,height:size.height),kind:k,saved:{slot.saved},name:slot.name+" panel"){pick($0,slot)}.id(slot).offset(x:200)
   .transition(.opacity)
   DeskName(name:k==Slot.blank ? "Blank Plate":names[Slot.near(k)],at:Drum.place(k),all:Plates.kinds.count).offset(x:20,y:16)
   VStack(alignment:.leading,spacing:9){
    ForEach(Array(Slot.allCases.enumerated()),id:\.element){i,s in
     DeskRow(name:s.name,on:s==slot,glow:glow,wait:0.05*Double(i+1),act:{withAnimation(desk.reduced ? nil:.easeOut(duration:0.2)){desk.turn(s)}}){
      VStack(spacing:4){
       ZStack{if let p=plates.front(s,kind(s)){PlateImage(print:p,unit:0.7)}}.frame(width:160,height:56)
       Word(s.name,cap:8.4).foregroundStyle(s==slot ? glow:CaseStyle(skin).text)
      }
     }
    }
   }.offset(x:20,y:76)
   DeskKeys(both:all){
    withAnimation(desk.reduced ? nil:.easeOut(duration:0.12)){all.toggle()}
    if all{for s in Slot.allCases{put(k,s)}}
   }.frame(width:size.width-20,alignment:.trailing).offset(y:14)
  }.frame(width:size.width,height:size.height,alignment:.topLeading)
  .onAppear{prepare()}.onDisappear{plates.end()}.onChange(of:[volume,transpose,speed]){prepare()}.onChange(of:slot){prepare()}
 }
}
/// The style of everything: the case, the three panels, what the song lies on and the film.
enum Wardrobe{
 private static var later:DispatchWorkItem?
 static func wear(_ i:Int){
  let d=UserDefaults.standard
  d.set(i,forKey:"caseHardware")
  for s in Slot.allCases where s.saved != Slot.blank{d.set(Slot.near(i),forKey:s.key)} // a covered place stays covered, with a plate of the new style
  withAnimation(.timingCurve(0.3,0,0.2,1,duration:0.42)){d.set(-1,forKey:Carrier.key)} // and what the song lies on
  // the film is changed once one stays with a style
  later?.cancel();guard let scene=styleFilms[i] else{return}
  let w=DispatchWorkItem{if d.integer(forKey:"caseHardware")==i{NotificationCenter.default.post(name:.styleFilmChosen,object:scene)}}
  later=w;DispatchQueue.main.asyncAfter(deadline:.now()+0.3,execute:w)
 }
}
/// The modules stand around a drum that turns up and down; the one in front is on the player.
private struct Drum:View{
 @ObservedObject var plates:Plates
 let slot:Slot,size:CGSize,low:CGFloat,kind:Int,saved:()->Int,name:String,pick:(Int)->Void
 @StateObject private var slide:Slide
 @State private var swipe=Swipe()
 @State private var start:Int?
 @State private var on=false
 static func place(_ kind:Int)->Int{Plates.kinds.firstIndex(of:kind) ?? 0}
 init(plates:Plates,slot:Slot,size:CGSize,low:CGFloat=14,kind:Int,saved:@escaping()->Int,name:String,pick:@escaping(Int)->Void){
  self.plates=plates;self.slot=slot;self.size=size;self.low=low;self.kind=kind;self.saved=saved;self.name=name;self.pick=pick
  _slide=StateObject(wrappedValue:Slide(Drum.place(kind)))
 }
 private var at:Int{Drum.place(saved())} // what is saved, for the keys and the wheel
 private func go(_ k:Int){let k=min(Plates.kinds.count-1,max(0,k));if k != at{pick(Plates.kinds[k])}}
 private func hand(_ from:CGPoint,_ p:CGPoint,_ ended:Bool){
  if start==nil{guard !ended else{return};start=at}
  let dy=p.y-from.y
  if abs(dy)>=18{go((start ?? 0)-(dy>0 ? 1:-1)*(1+Int((abs(dy)-18)/70)))}
  else if ended,abs(p.y-mid)>half{go(at+(p.y<mid ? -1:1))}
  if ended{start=nil}
 }
 private var mid:CGFloat{size.height/2+low}
 private var half:CGFloat{Slot.half}
 private func card(_ i:Int)->some View{
  let d=Double(i)-slide.at,q=abs(d),s=CGFloat(d<0 ? -1:1),near=min(1.25,max(-1.25,d)),shot=plates.at(slot,Plates.kinds[i],d,d==0 && slide.still)
  return ZStack{if let (p,x)=shot{
   // between two photographs the last one is made a little lower or higher, so that it turns without steps
   PlateImage(print:p,unit:Slot.unit).scaleEffect(x:1,y:CGFloat(min(1.6,max(0.6,cos(Slot.angle(near))/cos(Slot.angle(x))))))
  }}.frame(width:size.width,height:2*half)
  .colorMultiply(Color(white:Double(along(q,[1,0.68,0.3]))))
  .shadow(color:.black.opacity(0.7),radius:9,y:7)
  .scaleEffect(along(q,[1,Slot.small,Slot.small*0.88]))
  .opacity(on && shot != nil ? min(1,max(0,(1.55-q)/0.5)):0).animation(Desk.shared.reduced ? nil:.easeOut(duration:0.16),value:shot != nil)
  .position(x:size.width/2-8,y:mid+(on ? s*Slot.step*along(q,[0,1,1.5]):0)).zIndex(30-q)
 }
 var body:some View{
  ZStack{
   ZStack{ForEach(Array(Plates.kinds.indices).filter{abs(Double($0)-slide.at)<1.6},id:\.self){card($0)}}.frame(width:size.width,height:size.height).allowsHitTesting(false)
   PointerSurface(shapes:{p in abs(p.y-mid)>half && Plates.kinds.indices.contains(at+(p.y<mid ? -1:1)) ? .pointingHand:nil}){from,p,ended,_ in hand(from,p,ended)}.background(Spot_(swipe:swipe))
   .accessibilityElement().accessibilityLabel(name).accessibilityValue(kind==Slot.blank ? "Blank plate":names[Slot.near(kind)]).accessibilityAdjustableAction{go(at+($0 == .increment ? 1:-1))}
  }.frame(width:size.width,height:size.height)
  .modifier(Arrows{k in switch k{case 126,123:go(at-1);case 125,124:go(at+1);default:return false};return true})
  .onAppear{swipe.begin(true){go(at+$0)};if Desk.shared.reduced{on=true}else{withAnimation(.timingCurve(0.22,0.75,0.2,1,duration:0.46)){on=true}}}
  .onDisappear{swipe.end()}
  .onChange(of:kind){slide.go(Drum.place(kind))}
 }
}
