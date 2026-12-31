import AppKit
import SwiftUI

// The style of everything is chosen in a walnut cabinet. The machine that is chosen stands on the top shelf under a lamp of its
// own, the others of its set on the shelves below. Cabinet, machines and shadows were photographed with one camera and one light:
// the empty cabinet, the shelves with what stands on them, and each big machine together with the shadow and the glow it throws
// on the wood. So a machine can move along the shelf, and its shadow goes with it.

/// A set of styles, as it stands on the shelves.
struct Suite:Identifiable{
 let id:String,name:String
 /// The styles in their order, the photograph of each, and what it is called.
 let kinds:[Int],shots:[Int],titles:[String]
 static let fundamentals=Suite(id:"F",name:"Fundamentals",kinds:Array(catalogue.prefix(12)),shots:Array(catalogue.prefix(12)),titles:catalogue.prefix(12).map{names[$0]})
 /// Only sets whose styles the player can wear.
 static var all=[fundamentals]
 static func title(_ kind:Int)->String{let s=of(kind);return s.kinds.firstIndex(of:kind).map{s.titles[$0]} ?? ""}
 static func of(_ kind:Int)->Suite{all.first{$0.kinds.contains(kind)} ?? fundamentals}
}
/// The measures of the cabinet in points, as it was photographed.
private struct Shelves{
 let wide:Bool
 var tag:String{wide ? "w":"s"}
 var size:CGSize{wide ? CGSize(width:626,height:382):CGSize(width:477,height:470)}
 /// How much more of the wood the photograph shows: at each side, above, below.
 var more:(CGFloat,CGFloat,CGFloat){wide ? (330,90,130):(40,60,90)}
 func columns(_ s:Suite)->Int{s.kinds.count/(wide ? 2:3)}
 static let board:CGFloat=9        // how thick the sides are
 static let top=CGSize(width:626,height:235) // a big machine with its shadow
 static let way:CGFloat=470        // from the middle of the shelf until it is gone
}

/// The photographs, opened beside the main thread and only as long as one chooses.
private final class Negatives:ObservableObject{
 @Published private(set) var all=[String:CGImage]()
 private var asked=Set<String>(),alive=true
 private static let line=DispatchQueue(label:"cabinet",qos:.userInitiated,attributes:.concurrent)
 private static func open(_ n:String)->CGImage?{
  guard let u=Bundle.main.url(forResource:n,withExtension:"heic",subdirectory:"cabinet"),let s=CGImageSourceCreateWithURL(u as CFURL,nil),let im=CGImageSourceCreateImageAtIndex(s,0,nil),
        let c=CGContext(data:nil,width:im.width,height:im.height,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedFirst.rawValue|CGBitmapInfo.byteOrder32Little.rawValue) else{return nil}
  c.draw(im,in:CGRect(x:0,y:0,width:im.width,height:im.height));return c.makeImage()
 }
 func want(_ names:[String]){
  for n in names where asked.insert(n).inserted{
   Self.line.async{[weak self] in let im=autoreleasepool{Self.open(n)};DispatchQueue.main.async{guard let self,self.alive else{return};self.all[n]=im}}
  }
 }
 func end(){alive=false;all=[:]}
 static let places:[String:[[CGFloat]]]={
  guard let u=Bundle.main.url(forResource:"places",withExtension:"json",subdirectory:"cabinet"),let d=try? Data(contentsOf:u) else{return [:]}
  return (try? JSONDecoder().decode([String:[[CGFloat]]].self,from:d)) ?? [:]
 }()
}

/// Moves the big machines: the new one pushes in from one side, the old one leaves at the other. One may change one's mind on the way.
private final class Stagehand:ObservableObject{
 struct Actor:Identifiable{let id:Int;var x:Double,v:Double,goal:Double} // x: 0 is the middle, 1 is gone
 private(set) var on:[Actor]
 private var clock:Timer?,last=0.0
 init(_ k:Int){on=[Actor(id:k,x:0,v:0,goal:0)]}
 deinit{clock?.invalidate()}
 func bring(_ k:Int,from side:Double){
  if Desk.shared.reduced{on=[Actor(id:k,x:0,v:0,goal:0)];objectWillChange.send();return}
  for i in on.indices where on[i].id != k{on[i].goal = on[i].goal==0 ? -side:on[i].goal}
  if let i=on.firstIndex(where:{$0.id==k}){on[i].goal=0}
  else{
   // it follows right behind the one that stands furthest out on its side
   let edge=on.map{$0.x*side}.max() ?? 0
   on.append(Actor(id:k,x:side*max(1,min(1.6,edge+0.75)),v:0,goal:0))
  }
  guard clock==nil else{return}
  last=ProcessInfo.processInfo.systemUptime
  let t=Timer(timeInterval:1/120,repeats:true){[weak self] t in guard let self else{t.invalidate();return};self.step()}
  clock=t;RunLoop.main.add(t,forMode:.common)
 }
 private func step(){
  let now=ProcessInfo.processInfo.systemUptime;var left=min(0.05,now-last);last=now
  let w=14.0 // it sets off softly and comes to rest without going too far
  while left>0{let dt=min(left,1/240);left-=dt;for i in on.indices{let a=w*w*(on[i].goal-on[i].x)-2*w*on[i].v;on[i].v+=a*dt;on[i].x+=on[i].v*dt}}
  on.removeAll{$0.goal != 0 && abs($0.x)>0.97}
  if on.count==1,abs(on[0].x)<0.0006,abs(on[0].v)<0.01{on[0].x=0;on[0].v=0;clock?.invalidate();clock=nil}
  objectWillChange.send()
 }
}

struct StyleChoice:View{
 let skin:Int,size:CGSize,wide:Bool
 @ObservedObject private var desk=Desk.shared
 @StateObject private var stock=Negatives()
 @StateObject private var stage:Stagehand
 @State private var suite:Suite
 @State private var over:Int?
 @State private var swipe=Swipe()
 init(skin:Int,size:CGSize,wide:Bool){
  self.skin=skin;self.size=size;self.wide=wide
  let k=Desk.shared.wish ?? skin
  _stage=StateObject(wrappedValue:Stagehand(k));_suite=State(initialValue:Suite.of(k))
 }
 private var kind:Int{desk.wish ?? skin}
 private var room:Shelves{Shelves(wide:wide)}
 /// Where the cabinet lies in the frame: in the middle, a frame of another shape shows more or less of the wood.
 private var at:CGPoint{CGPoint(x:(size.width-room.size.width)/2,y:max(0,(size.height-room.size.height)/2))}
 /// In a low window the whole cabinet stands a little further away, so that the last shelf is there too.
 private var near:CGFloat{min(1,size.height/(room.size.height-7))}
 private func shot(_ k:Int)->String{let s=Suite.of(k);return s.id+String(s.shots[s.kinds.firstIndex(of:k) ?? 0])}
 private func prepare(){
  stock.want(["empty"+room.tag,"row"+suite.id+room.tag,shot(kind)])
  stock.want(Suite.all.map{"row"+$0.id+room.tag}+suite.kinds.map(shot))
 }
 /// The keys and the wheel hold on to the view they began with, so what is chosen is read from where it is kept.
 private var chosen:Int{Desk.shared.wish ?? UserDefaults.standard.object(forKey:"caseHardware") as? Int ?? 3}
 private func pick(_ k:Int){
  if k != chosen{desk.wish(k)}
 }
 private func go(_ by:Int){
  guard let i=suite.kinds.firstIndex(of:chosen) else{pick(suite.kinds[0]);return}
  let j=i+by;if suite.kinds.indices.contains(j){pick(suite.kinds[j])}
 }
 @ViewBuilder private func photo(_ n:String,_ w:CGFloat,_ h:CGFloat)->some View{
  if let im=stock.all[n]{Image(decorative:im,scale:1).resizable().interpolation(.high).frame(width:w,height:h)}
 }
 var body:some View{
  let glow=CaseStyle(skin).glow,room=room,at=at,z=room.size,m=room.more,inner=z.width-2*Shelves.board
  ZStack(alignment:.topLeading){
   ZStack(alignment:.topLeading){
   photo("empty"+room.tag,z.width+2*m.0,z.height+m.1+m.2).offset(x:at.x-m.0,y:at.y-m.1)
   // what stands on the shelves: the sets lie side by side, and the shelves show one of them
   ZStack(alignment:.topLeading){
    let n=Suite.all.firstIndex{$0.id==suite.id} ?? 0
    ForEach(Array(Suite.all.enumerated()),id:\.element.id){i,s in
     photo("row"+s.id+room.tag,z.width,z.height).offset(x:CGFloat(i-n)*z.width-Shelves.board)
    }
   }.frame(width:inner,height:z.height,alignment:.topLeading).clipped().offset(x:at.x+Shelves.board,y:at.y)
   ZStack(alignment:.topLeading){
    ForEach(stage.on){a in
     let x=a.x*Shelves.way
     photo(shot(a.id),Shelves.top.width,Shelves.top.height)
      .colorMultiply(Color(white:1-0.7*min(1,abs(a.x)*1.25)*min(1,abs(a.x)*1.25))) // out of the light of the lamp
      .offset(x:(z.width-Shelves.top.width)/2+x-Shelves.board)
    }
   }.frame(width:inner,height:Shelves.top.height,alignment:.topLeading).clipped().offset(x:at.x+Shelves.board,y:at.y)
   line(glow).offset(x:at.x,y:at.y)
   keys.offset(x:at.x,y:at.y)
   }.frame(width:size.width,height:size.height,alignment:.topLeading).scaleEffect(near,anchor:.top)
   if Suite.of(kind).id != "F"{ // a machine of the first set bears its name on a plate
    Text(Suite.title(kind)).font(.system(size:17,weight:.bold)).tracking(-0.2).foregroundStyle(Color(hex:0xf4ebdd)).shadow(color:.black.opacity(0.85),radius:2.5,y:1)
    .id(kind).transition(desk.reduced ? .identity:.asymmetric(insertion:.opacity.animation(.easeOut(duration:0.18).delay(0.1)),removal:.opacity.animation(.easeIn(duration:0.09)))) // one goes before the other comes
    .frame(width:size.width).offset(y:max(48,at.y+50)).accessibilityHidden(true)
   }
   if Suite.all.count>1{SuiteSwitch(on:suite.id){s in withAnimation(desk.reduced ? nil:.timingCurve(0.3,0,0.2,1,duration:0.55)){suite=s};over=nil}.offset(x:16,y:14)}
   DeskKeys().frame(width:size.width-16,alignment:.trailing).offset(y:14)
  }.frame(width:size.width,height:size.height,alignment:.topLeading).background(Spot_(swipe:swipe))
  .modifier(Arrows{k in switch k{case 123:go(-1);case 124:go(1);case 126:go(-room.columns(suite));case 125:go(room.columns(suite));default:return false};return true})
  .onAppear{prepare();swipe.begin(false){go($0)}}.onDisappear{swipe.end();stock.end()}
  .onChange(of:suite.id){prepare()}
  .onChange(of:kind){was,k in
   let all=Suite.all.flatMap(\.kinds);stock.want([shot(k)]);stage.bring(k,from:(all.firstIndex(of:k) ?? 0)>(all.firstIndex(of:was) ?? 0) ? 1:-1)
  }
 }
 private func place(_ i:Int)->CGRect?{
  guard let p=Negatives.places[suite.id+room.tag],p.indices.contains(i) else{return nil}
  return CGRect(x:p[i][0],y:p[i][2],width:p[i][1]-p[i][0],height:p[i][3]-p[i][2])
 }
 /// A line of light on the edge of the shelf, under the one that is chosen; it runs along to the next.
 @ViewBuilder private func line(_ glow:Color)->some View{
  ZStack(alignment:.topLeading){
   if let i=over,suite.kinds[i] != kind,let r=place(i){
    Capsule().fill(Color(hex:0xf4ebdd).opacity(0.42)).frame(width:r.width-6,height:1.4).offset(x:r.minX+3,y:r.maxY+1.7)
   }
   if let i=suite.kinds.firstIndex(of:kind),let r=place(i){
    Capsule().fill(glow.mix(0.2)).frame(width:r.width-6,height:1.6).shadow(color:glow.opacity(0.75),radius:3).shadow(color:glow.opacity(0.4),radius:7,y:-3)
     .offset(x:r.minX+3,y:r.maxY+1.6).animation(desk.reduced ? nil:.timingCurve(0.3,0,0.2,1,duration:0.36),value:kind)
     .id(suite.id+String(Int(r.maxY))).transition(.opacity.animation(.easeOut(duration:0.18)))
   }
  }.frame(width:room.size.width,height:room.size.height,alignment:.topLeading).allowsHitTesting(false)
 }
 private var keys:some View{
  ZStack(alignment:.topLeading){
   ForEach(Array(suite.kinds.enumerated()),id:\.element){i,k in
    if let r=place(i){
     let name=suite.titles[i]
     Button{pick(k)}label:{Color.clear.contentShape(Rectangle())}.buttonStyle(.plain)
      .frame(width:r.width+8,height:r.height+12).offset(x:r.minX-4,y:r.minY-4)
      .onHover{if $0{over=i}else if over==i{over=nil}}.help(name).accessibilityLabel(name).accessibilityAddTraits(k==kind ? .isSelected:[])
    }
   }
  }.frame(width:room.size.width,height:room.size.height,alignment:.topLeading)
 }
}
private extension Color{
 /// A little nearer to white, as the middle of a light is.
 func mix(_ q:Double)->Color{let c=NSColor(self).usingColorSpace(.sRGB) ?? .white;return Color(red:c.redComponent+(1-c.redComponent)*q,green:c.greenComponent+(1-c.greenComponent)*q,blue:c.blueComponent+(1-c.blueComponent)*q)}
}
/// Which set stands on the shelves.
private struct SuiteSwitch:View{
 let on:String,go:(Suite)->Void
 @Namespace private var space
 var body:some View{
  HStack(spacing:0){
   ForEach(Suite.all){s in
    let lit=s.id==on
    Button{if !lit{go(s)}}label:{
     HStack(spacing:6){Text(s.name).font(.system(size:12.5,weight:.semibold)).foregroundStyle(Color(hex:lit ? 0xfff3e2:0xa89b8b));Text(String(s.kinds.count)).font(.system(size:11,weight:.medium)).foregroundStyle(Color(hex:lit ? 0xb9aa98:0x7d7266))}
     .padding(.horizontal,11).frame(height:25)
     .background{if lit{RoundedRectangle(cornerRadius:4).fill(LinearGradient(colors:[Color(hex:0x3a3029),Color(hex:0x2a221c)],startPoint:.top,endPoint:.bottom)).overlay(RoundedRectangle(cornerRadius:4).strokeBorder(Color(hex:0x6b5c4d).opacity(0.5),lineWidth:0.5)).matchedGeometryEffect(id:"lit",in:space)}}
     .contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityLabel(s.name).accessibilityValue("\(s.kinds.count) styles").accessibilityAddTraits(lit ? .isSelected:[])
   }
  }.padding(2).background(Color(hex:0x080504),in:RoundedRectangle(cornerRadius:6)).overlay(RoundedRectangle(cornerRadius:6).strokeBorder(Color(hex:0x332a22),lineWidth:1)).shadow(color:.black.opacity(0.6),radius:4,y:2)
 }
}
