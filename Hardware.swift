import ImageIO
import AppKit
import SwiftUI

let names=["Tungsten Silver","Blues Bakelite","Green Phosphor","Titanium Deck","Brass Gear","Obsidian","Wine Bakelite","Moon Phase","Walnut Slate","Bone China","Dive Gauge","Studio Orange","Black Kintsugi","Glacier Tape","Graphite Press","Copper Groove"]
let lamps=[0xffb543,0x372210,0xa2ff84,0xff5339,0xff952c,0xa1eaff,0x441d09,0xd3edff,0xffd493,0x482c18,0x9ffada,0xff7044,0xffdb8b,0x80eeff,0x201910,0xff9c65]


// Stored ids 0...5 belong to the first release. Keep them stable across updates.
let catalogue=[6,7,8,9,10,11,12,13,14,15,1,3,0,2,4,5]
private let titlesOnGlass=["VARI  •  SPEED","T A P E    S P E E D","V A R I   S P E E D","S P E E D","V A R I    S P E E D","R A T E","TAPE SPEED","","TAPE RATE","VITESSE","VARI SPEED","SPEED","V A R I","PLAY RATE","TAPE SPEED","VARISPEED"]
// Use permanent hardware ids, independent of picker order.
private struct Lettering{
 let face,digits:String
 let tracking,size:CGFloat
 init(_ f:String,_ d:String,_ space:CGFloat,_ height:CGFloat){
 face=f;digits=d;tracking=space;size=height
 }
 static let standard=Lettering("Menlo-Bold","Menlo-Bold",1.25,10)
 static let byID:[Int:Lettering]=[
 6:.init("Copperplate-Bold","Baskerville-Bold",0.8,10.3),
 7:.init("AvenirNext-DemiBold","AvenirNext-Medium",1.6,9.6),
 8:.init("AmericanTypewriter-Bold","AmericanTypewriter-Semibold",0.55,10),
 9:.init("Didot-Bold","Didot-Bold",1.1,10.3),
 10:.init("DINCondensed-Bold","DINAlternate-Bold",1.8,12.5),
 11:.init("HelveticaNeue-CondensedBlack","HelveticaNeue-CondensedBold",1,11.8),
 12:.init("Optima-Bold","Optima-Regular",1.55,10),
 13:.init("Futura-Medium","Futura-Medium",1.25,9.5),
 14:.init("AvenirNextCondensed-Heavy","Menlo-Bold",1.6,11),
 15:.init("GillSans-SemiBoldItalic","GillSans-SemiBoldItalic",1.2,10.5),
 1:.init("HoeflerText-Black","HoeflerText-Regular",0.85,10),
 3:standard]
 static subscript(id:Int)->Self{byID[id] ?? standard}
 var label:Font{.custom(face,fixedSize:size)}
 func number(_ height:CGFloat)->Font{.custom(digits,fixedSize:height).monospacedDigit()}
}
/// Over a number: a drag up or right makes it larger, down or left smaller.
struct NumberDrag:View{
 let value:()->Int,range:ClosedRange<Int>
 let set:(Int)->Void
 @State private var held:Int? // the number when it was taken hold of
 @State private var way:Axis? // as the drag began; it keeps to that
 var body:some View{
 PointerSurface(cursor:.openHand){origin,pos,ended,_ in
 let base=held ?? value(),dx=pos.x-origin.x,up=origin.y-pos.y
 held=base;if way==nil,max(abs(dx),abs(up))>3{way=abs(dx)>abs(up) ? .horizontal:.vertical}
 if let way{
 let new=min(range.upperBound,max(range.lowerBound,base+Int(((way == .horizontal ? dx:up)*(NSEvent.modifierFlags.contains(.shift) ? 0.1:0.5)).rounded())))
 if new != value(){set(new)}
 }
 if ended{held=nil;way=nil}
 }
 }
}
let ivory=Color(hex:0xf9dec1), fire=Color(hex:0xff6745), carbon=Color(hex:0x241e19)
/// Every style is cut from one sheet of material. The panels, the keys and the case all take it at the same scale:
/// 2172 pixels of a picture are 560 points on the screen, and none of it is ever stretched.
enum Stock{
 static let scale:CGFloat=2172/560
 private static let lock=NSLock()
 private static var made:[String:CGImage]=[:]
 private static func picture(_ name:String,_ type:String="jpg")->CGImage{
 lock.lock();defer{lock.unlock()}
 if let ready=made[name]{return ready}
 let src=CGImageSourceCreateWithURL(Bundle.main.url(forResource:name,withExtension:type,subdirectory:"dials")! as CFURL,nil)!
 let cg=CGImageSourceCreateImageAtIndex(src,0,[kCGImageSourceShouldCacheImmediately:true] as CFDictionary)!
 made[name]=cg
 return cg
 }
 /// Repeats without a visible joint in both directions.
 static func sheet(_ id:Int)->Image{Image(decorative:picture("Sheet"+String(id)),scale:scale)}
 /// What the years did to a whole case panel: worn edges, faded places, old wax. It is soft, so it may be pulled to any
 /// size, and it lies on a panel once: that keeps the sheet below it from showing that it repeats.
 /// No two panels of the case age alike: each has a picture of its own, or takes the common one another way round.
 enum Lie:String,CaseIterable{case source,deck,shelf}
 static func age(_ id:Int,_ lie:Lie = .source)->CGImage{
 let plain=picture("Age"+String(id),"png");if lie == .source{return plain}
 let key="Age"+String(id)+lie.rawValue
 if Bundle.main.url(forResource:key,withExtension:"png",subdirectory:"dials") != nil{return picture(key,"png")}
 lock.lock();defer{lock.unlock()}
 if let ready=made[key]{return ready}
 let w=plain.width,h=plain.height
 guard let c=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return plain}
 c.translateBy(x:CGFloat(w),y:lie == .shelf ? CGFloat(h):0);c.scaleBy(x:-1,y:lie == .shelf ? -1:1)
 c.draw(plain,in:CGRect(x:0,y:0,width:w,height:h))
 let turned=c.makeImage() ?? plain;made[key]=turned;return turned
 }
}
private struct CaseKey:EnvironmentKey{static let defaultValue=3}
extension EnvironmentValues{
 var caseID:Int{get{self[CaseKey.self]}set{self[CaseKey.self]=newValue}}
}
struct CaseStyle{
 var engraving:Color{Finish.all[id].ink}
 let id:Int
 init(_ value:Int){id=catalogue.prefix(12).contains(value) ? value:3}
 var glow:Color{Color(hex:[0,0xffda86,0,0xff6745,0,0,0xffb456,0x91d9ff,0xffb364,0xff985a,0x64efba,0xff7745,0xffcf69,0x77e7ff,0xffcb82,0xff935e][id])}
 var text:Color{Color(hex:[0,0xffe4ad,0,0xf9dec1,0,0,0xffddb2,0xcfe9ff,0xffdab2,0xffedcb,0xb2f4de,0xffd2a8,0xffe0a0,0xc0f6ff,0xffebca,0xffc79f][id])}
 var metal:Color{Finish.all[id].rim}
 var shade:Color{Color(hex:[0,0x0b2428,0,0x191715,0,0,0x2d0d10,0x0d192c,0x27190f,0x2b231c,0x0e2420,0x281b15,0x1e101d,0x122633,0x1b1a18,0x2e1913][id])}
}
private struct Etch:ViewModifier{
 @Environment(\.caseID) var id
 func body(content:Content)->some View{
 let f=Finish.all[id]
 content.foregroundStyle(f.ink).shadow(color:f.light ? .white.opacity(id==11 ? 0.22:0.45):.black.opacity(0.85),radius:0.45,y:0.65)
 }
}
private struct Recess:View{
 @Environment(\.caseID) var id
 var body:some View{
 LinearGradient(colors:[Color(hex:0x080807),id==3 ? Color(hex:0x201e1c):CaseStyle(id).shade],startPoint:.topLeading,endPoint:.bottomTrailing)
 }
}
let faces:[NSImage]=names.indices.map{NSImage(contentsOf:Bundle.main.url(forResource:"Face"+String($0),withExtension:"jpg",subdirectory:"dials")!)!}
// Optical centres of the knobs in the pictures of the old panels, measured on 700 × 280.
private struct Shaft{
 let center:CGPoint,radius:CGFloat
 init(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat){center=CGPoint(x:x/1.4,y:y/1.4);radius=r/1.4}
 static let all=[Shaft(553,134,95),Shaft(544,134,98),Shaft(559,130,94),Shaft(552,134,104),Shaft(550,132,101),Shaft(563,134,99),Shaft(546,135,98),Shaft(552,137,106),Shaft(554,137,107),Shaft(546,136,97),Shaft(546,135,97),Shaft(551,136,105),Shaft(551,133,104),Shaft(554,136,107),Shaft(546,135,99),Shaft(553,136,107)]
}
private struct RotorProfile:Shape{
 let kind:Int
 func path(in rect:CGRect)->Path{
 guard [4,6,9,10].contains(kind) else{return Path(ellipseIn:rect)}
 var path=Path()
 for i in 0..<720{
 let t=Double(i)*Double.pi/360
 let cut=kind==4 ? (cos(t*30)>0 ? 0.0:0.085):(kind==10 ? 0.092:0.122)*pow((1-cos(10*t))/2,0.74)
 let r=rect.width*0.498*(1-cut)
 let pt=CGPoint(x:rect.midX+r*sin(t),y:rect.midY-r*cos(t))
 if i==0{path.move(to:pt)}else{path.addLine(to:pt)}
 }
 path.closeSubpath()
 return path
 }
}
struct StyleKnob:View{
 @AppStorage("caseHardware") private var id=3
 @State private var hover=false
 var body:some View{
 let skin=CaseStyle(id)
 Button{if Desk.shared.open,Desk.shared.topic == .style{Desk.shared.close(true)}else{Desk.shared.show(.style)}}label:{
 ZStack{
 Circle().fill(skin.shade).frame(width:32,height:32)
 .overlay(Circle().strokeBorder((skin.id==11 ? skin.sheen.opacity(0.42):Finish.all[skin.id].rim.opacity(0.65)),lineWidth:0.7))
 ForEach(-5...5,id:\.self){n in
 Capsule().fill(skin.text).frame(width:1,height:n%5==0 ? 3:1.6).offset(y:-13.5).rotationEffect(.degrees(Double(n)*27))
 }
 let shaft=Shaft.all[skin.id]
 let scale=11.5/shaft.radius
 ZStack{
 Circle().fill(.black)
 if skin.id==11{ // the white knob of its panels
 Circle().fill(LinearGradient(colors:[Mould(11).top,Mould(11).low],startPoint:.top,endPoint:.bottom)).overlay(Circle().strokeBorder(.linearGradient(colors:[.white.opacity(0.8),.black.opacity(0.35)],startPoint:.top,endPoint:.bottom),lineWidth:0.7)).padding(0.6)
 }else{
 Image(nsImage:faces[skin.id]).resizable().interpolation(.high).frame(width:500*scale,height:200*scale)
 .offset(x:(250-shaft.center.x)*scale,y:(100-shaft.center.y)*scale)
 .frame(width:23,height:23).clipShape(RotorProfile(kind:skin.id))
 }
 Capsule().fill(skin.id==3 || skin.id==11 ? fire:skin.text).frame(width:1.5,height:5.5)
 .overlay(Capsule().stroke(.black.opacity(0.75),lineWidth:0.6)).offset(y:-7.5)
 }.frame(width:23,height:23).shadow(color:.black,radius:1,y:1).allowsHitTesting(false)
 .rotationEffect(.degrees(hover ? 12:0))
 .animation(.easeInOut(duration:0.2),value:hover)
 .animation(.easeInOut(duration:0.24),value:id)
 }.frame(width:38,height:38).contentShape(Rectangle())
 }.buttonStyle(.plain).onHover{hover=$0}.help("Choose a style").accessibilityLabel("Style knob · Choose a style")
 }
}
/// The metal of the panels, and the light on it.
struct Metal:View{
 @Environment(\.caseID) private var id
 var body:some View{
 Stock.sheet(id).resizable(resizingMode:.tile).interpolation(.high)
 }
}
struct Age:View{
 @Environment(\.caseID) private var id
 var lie=Stock.Lie.source
 var body:some View{Image(decorative:Stock.age(id,lie),scale:1).resizable().interpolation(.high)}
}
struct Rim:View{
 @Environment(\.caseID) private var id
 var bottom:CGFloat=6
 var shape:UnevenRoundedRectangle{UnevenRoundedRectangle(topLeadingRadius:6,bottomLeadingRadius:bottom,bottomTrailingRadius:bottom,topTrailingRadius:6,style:.continuous)}
 var body:some View{shape.strokeBorder(.linearGradient(colors:[CaseStyle(id).sheen.opacity(CaseStyle(id).shine),.black.opacity(0.3),.black.opacity(0.76)],startPoint:.top,endPoint:.bottom),lineWidth:1.2)}
}
struct Plate:View{
 var bottom:CGFloat=6
 var lie=Stock.Lie.source
 var wear=1.0 // less on something small, where the years of a whole panel would be pressed together
 var body:some View{
 let rim=Rim(bottom:bottom)
 ZStack{
 Metal()
 Age(lie:lie).opacity(wear)
 LinearGradient(colors:[.white.opacity(0.16),.clear,.black.opacity(0.12)],startPoint:.top,endPoint:.bottom)
 }.clipShape(rim.shape).overlay(rim)
 .shadow(color:.black.opacity(0.85),radius:2,y:2).allowsHitTesting(false)
 }
}
/// The line of light below a glass that is let into the case.
private struct Lip:ViewModifier{
 @Environment(\.caseID) private var id
 func body(content:Content)->some View{content.shadow(color:CaseStyle(id).sheen.opacity(0.32),radius:0.5,y:0.7)}
}
struct GlassEdge:View{
 @Environment(\.caseID) private var id
 var radius:CGFloat=4
 var body:some View{RoundedRectangle(cornerRadius:radius).strokeBorder(.linearGradient(colors:[.black,.black.opacity(0.7),CaseStyle(id).sheen.opacity(0.36)],startPoint:.top,endPoint:.bottom),lineWidth:1)}
}
extension View{
 func glassPanel(_ radius:CGFloat=4)->some View{
 self.background(Recess().clipShape(RoundedRectangle(cornerRadius:radius)))
 .overlay(GlassEdge(radius:radius).allowsHitTesting(false))
 .modifier(Lip())
 }
 func engraved()->some View{self.modifier(Etch())}
}
/// Only what the label shows. The plain style of the system dims writing but not the light on its edge, and then pale metal swallows it.
struct Bare:ButtonStyle{func makeBody(configuration:Configuration)->some View{configuration.label}}
/// Two settings of one switch: a cap of the case's own metal slides in a dark slot and carries the name of the setting that is on.
struct SlotSwitch<Value:Hashable>:View{
 let name:String
 let choices:[(Value,String)]
 @Binding var value:Value
 var width:CGFloat=180
 var height:CGFloat=36
 @Environment(\.caseID) private var id
 @Environment(\.isEnabled) private var enabled
 @Environment(\.accessibilityReduceMotion) private var reduced
 var body:some View{
 let cell=(width-6)/CGFloat(choices.count)
 let at=choices.firstIndex{$0.0==value} ?? 0
 ZStack(alignment:.leading){
 Group{
  if id==11{Mould(11).face.clipShape(RoundedRectangle(cornerRadius:4)).overlay(RoundedRectangle(cornerRadius:4).strokeBorder(Mould(11).edge(false),lineWidth:1)).shadow(color:.black.opacity(0.85),radius:2,y:2)} // white, like its other keys
  else{Plate(bottom:4,wear:0.3).overlay{if [1,6,10,12,14].contains(id){RoundedRectangle(cornerRadius:4).fill(LinearGradient(colors:[.white.opacity(0.2),.white.opacity(0.09)],startPoint:.top,endPoint:.bottom))}}}
 }.overlay(RoundedRectangle(cornerRadius:4).strokeBorder(.black.opacity(0.45),lineWidth:0.5))
 .frame(width:cell,height:height-6).offset(x:3+cell*CGFloat(at))
 HStack(spacing:0){
 ForEach(Array(choices.enumerated()),id:\.offset){i,choice in
 Button{value=choice.0}label:{
 ZStack{
 Word(choice.1,cap:8.1).foregroundStyle(CaseStyle(id).text.opacity(0.55)).opacity(i==at ? 0:1)
 if id==11{Word(choice.1,cap:8.1).foregroundStyle(Mould(11).ink).opacity(i==at ? 1:0)}else{Word(choice.1,cap:8.1).engraved().opacity(i==at ? 1:0)}
 }.minimumScaleFactor(0.8).padding(.horizontal,4).opacity(enabled ? 1:0.62).frame(width:cell,height:height).contentShape(Rectangle())
 }.buttonStyle(Bare())
 }
 }.padding(.horizontal,3)
 }.frame(width:width,height:height).glassPanel()
 .brightness(enabled ? 0:-0.05)
 .animation(reduced ? nil:.spring(duration:0.2,bounce:0.12),value:at)
 .accessibilityRepresentation{Picker(name,selection:$value){ForEach(Array(choices.enumerated()),id:\.offset){Text($1.1).tag($1.0)}}}
 }
}
/// The fader of the small window, with the cap of the chosen mixer.
struct MiniGain:View{
 @AppStorage("volumeHardware") private var kind=3
 @Environment(\.caseID) private var skin
 private var mixer:Int{Slot.near(kind==Slot.blank ? skin:kind)}
 @ObservedObject var p:Player
 static let travel:CGFloat=44,rest:CGFloat=8 // how far the cap goes, and the room above it
 static func level(_ y:CGFloat)->Int{Int(((rest+travel-y)/travel*100).rounded())}
 var body:some View{
 VStack(spacing:1){
 ZStack(alignment:.top){
 Rail().frame(width:5,height:Self.travel+8).offset(y:Self.rest-4)
 GraphiteCap(horizontal:false).scaleEffect(0.62).frame(width:26,height:16).offset(y:Self.rest-8+Self.travel*(1-CGFloat(p.volume)/100))
 }.frame(width:26,height:Self.travel+2*Self.rest,alignment:.top)
 .overlay(PointerSurface{_,pos,_,clicks in p.setVolume(clicks>=2 ? 100:Self.level(pos.y))})
 .help("Drag up or down to change the volume · Double-click for 100%")
 .accessibilityElement(children:.ignore).accessibilityLabel("Volume").accessibilityValue("\(p.volume)%")
 .accessibilityAdjustableAction{direction in p.setVolume(p.volume+(direction == .increment ? 5:-5))}
 Text("\(p.volume)").opacity(p.muted ? 0.4:1).font(.system(size:10,weight:.semibold,design:.monospaced)).foregroundStyle(CaseStyle(skin).text.opacity(0.85)).fixedSize().frame(width:26,height:13)
 .overlay(NumberDrag(value:{p.volume},range:0...100,set:{p.setVolume($0)})).help("Drag to change the volume").accessibilityHidden(true)
 }.environment(\.finishID,mixer)
 }
}
func prepareStudioSurfaces(){
 DispatchQueue.global(qos:.utility).async{
 let set=UserDefaults.standard
 let skin=CaseStyle(set.object(forKey:"caseHardware") as? Int ?? 3).id
 _ = Stock.sheet(skin);for lie in Stock.Lie.allCases{_ = Stock.age(skin,lie)}
 prepareStudioDisc()
 }
}
private struct Finish {
 let ink:Color
 let glass:Color
 let scale:Color
 let accent:Color
 let rim:Color
 let light:Bool
 
 init(_ text:Int,_ window:Int,_ marks:Int,_ needle:Int,_ edge:Int,_ pale:Bool=false){
 ink=Color(hex:text);glass=Color(hex:window);scale=Color(hex:marks);accent=Color(hex:needle);rim=Color(hex:edge);light=pale
 }
 static let all:[Finish]=[
 .init(0xffebcc,0x261507,0xffb543,0xffed91,0x9a9184),
 .init(0xffdf9d,0xffdf9d,0x372210,0xb63812,0xc89756,false),
 .init(0xe4ffce,0x081906,0xa2ff84,0xd6ff79,0x859378),
 .init(0x241e19,0xffe6ad,0x492912,0xe8390e,0xc8b9a8,true),
 .init(0xffdfac,0x1b1009,0xffa143,0xffdb95,0xb4834c),
 .init(0xebeaff,0x0e1021,0xa1eaff,0xd0bdff,0xa3a4c2),
 .init(0xffdfb1,0xffd494,0x441d09,0xb82807,0xc68e4f,false),
 .init(0xd9edff,0x091931,0xd9edff,0xffbf69,0xbfcbd8),
 .init(0xffefdb,0x291607,0xffd493,0xff994a,0xb5a48e),
 .init(0x482c18,0xffebca,0x482c18,0xbf4718,0xb7afa1,true),
 .init(0xf4e0b1,0x041c19,0x9ffada,0xffcf75,0xb9965c),
 .init(0x231b15,0x241612,0xff9868,0xffe1ba,0x352d28,true),
 .init(0xffdb8b,0x200f15,0xffdb8b,0xff9055,0xca9f50),
 .init(0x122838,0x04172a,0x80eeff,0xf6ffff,0xc2deea,true),
 .init(0xffedd3,0xffe4b5,0x201910,0xb62816,0xb4b1ab),
 .init(0xffe6cb,0xf3e4c4,0x3a2013,0xb83c18,0xd08a63)]
}
private struct StillKey:EnvironmentKey{static let defaultValue=false}
private struct FinishKey:EnvironmentKey{static let defaultValue=3}
extension EnvironmentValues{
 /// Only a picture of a panel: nothing on it can be touched.
 var still:Bool{get{self[StillKey.self]}set{self[StillKey.self]=newValue}}
 var finishID:Int{get{self[FinishKey.self]}set{self[FinishKey.self]=newValue}}
}
private struct CraftCap:View{
 let kind:Int
 let horizontal:Bool
 // Local x spans the grip, y follows the track.
 private struct Spec{
 let width,height,radius:CGFloat
 let edge,body,bright,index:Int
 let ribs:Int
 init(_ w:CGFloat,_ h:CGFloat,_ r:CGFloat,_ a:Int,_ b:Int,_ c:Int,_ i:Int,_ n:Int){
 width=w;height=h;radius=r;edge=a;body=b;bright=c;index=i;ribs=n
 }
 }
 private static let styles:[Int:Spec]=[
 6:Spec(32,23,5,0x280c05,0x843b15,0xe99946,0xffdc8f,2),
 7:Spec(30,19,9,0x202735,0x9baaba,0xf6fbff,0x103150,3),
 8:Spec(33,22,2,0x17110e,0x463023,0xb97e4d,0xffdfab,6),
 9:Spec(32,23,6,0x644b32,0xd8bb86,0xfff8e0,0xa52c0b,0),
 10:Spec(30,25,4,0x181207,0x85622a,0xffdf90,0x72ffdc,4),
 11:Spec(34,20,1,0x0a0908,0x232324,0x6c6c69,0xff5d13,3),
 12:Spec(29,23,5,0x070405,0x191018,0x63444e,0xffd780,0),
 13:Spec(31,21,4,0x123e4c,0x76c0d4,0xedffff,0x003856,2),
 14:Spec(34,24,2,0x0a0a09,0x383536,0x848183,0xf9e6bb,5),
 15:Spec(31,22,7,0x311305,0xa85430,0xffc799,0x2b1009,1),
 1:Spec(33,21,10,0x050403,0x211a13,0x6e5c43,0xffce73,2)]
 var body:some View{
 Canvas{ctx,size in
 let spec=Self.styles[kind]!
 let w=spec.width+(horizontal ? -7:0),h=spec.height+(horizontal ? 13:0)
 let a=Color(hex:spec.edge),b=Color(hex:spec.body),c=Color(hex:spec.bright),d=Color(hex:spec.index)
 ctx.translateBy(x:size.width/2,y:size.height/2)
 if horizontal{ctx.rotate(by:.degrees(90))}
 let rect=CGRect(x:-w/2,y:-h/2,width:w,height:h)
 let shape=Path(roundedRect:rect,cornerRadius:spec.radius)
 let from=CGPoint(x:0,y:-h/2),to=CGPoint(x:0,y:h/2)
 ctx.fill(shape,with:.linearGradient(Gradient(colors:[c,b,a,b,c,b,a]),startPoint:from,endPoint:to))
 ctx.stroke(shape,with:.color(.black.opacity(0.9)),lineWidth:1)
 let inside=Path(roundedRect:rect.insetBy(dx:1.4,dy:1.5),cornerRadius:max(1,spec.radius-1))
 ctx.clip(to:inside)
 ctx.fill(inside,with:.linearGradient(Gradient(colors:[c,b,b,a,b,c,b]),startPoint:from,endPoint:to))
 ctx.fill(inside,with:.linearGradient(Gradient(colors:[a,.clear,.white.opacity(0.08),.clear,a]),startPoint:CGPoint(x:-w/2,y:0),endPoint:CGPoint(x:w/2,y:0)))
 func line(_ x:CGFloat,_ y:CGFloat,_ width:CGFloat,_ depth:CGFloat,_ shade:Color){
 ctx.fill(Path(roundedRect:CGRect(x:x,y:y,width:width,height:depth),cornerRadius:depth/2),with:.color(shade))
 }
 if spec.ribs>0{
 for side:CGFloat in [-1,1]{
 for j in 0..<spec.ribs{
 let y=side*(3+CGFloat(j)*(h/2-6)/CGFloat(max(1,spec.ribs-1)))
 line(-w/2+3,y+0.55,w-6,0.55,c.opacity(0.8))
 line(-w/2+3,y,w-6,0.65,.black.opacity(0.72))
 }
 }
 }
 if [6,1,12,10,13].contains(kind){
 for x in [-w/2+3,w/2-4]{line(x,-h/2,1,h,kind==13 ? .white:d.opacity(0.68))}
 }
 let length=w-([7,9,15].contains(kind) ? 10:5)
 line(-length/2-1,-1.4,length+2,3.4,c.opacity(0.58))
 line(-length/2-1,-1.6,length+2,3,.black)
 line(-length/2,-0.8,length,kind==11 ? 2:1.4,d)
 if [7,9,15].contains(kind){
 ctx.fill(Path(ellipseIn:CGRect(x:-2.3,y:-2.3,width:4.6,height:4.6)),with:.color(d))
 }
 }
 }
}
private struct GraphiteCap:View{
 @Environment(\.finishID) private var theme
 private var finish:Finish{Finish.all[theme]}
 let horizontal:Bool
 private static let caps=["GraphiteGain","GraphitePitch"].map{ name in
 NSImage(contentsOf:Bundle.main.url(forResource:name,withExtension:"png",subdirectory:"dials")!)!
 }
 var body:some View{
 Group{if [0,2,3,4,5].contains(theme){
 Image(nsImage:Self.caps[horizontal ? 1:0]).resizable().interpolation(.high)
 .frame(width:60,height:42)
 .overlay{Capsule().fill(finish.rim).frame(width:horizontal ? 1.4:24,height:horizontal ? 14:1.4)}
 }else{CraftCap(kind:theme,horizontal:horizontal).frame(width:60,height:42)}}
 .shadow(color:.black.opacity(0.65),radius:0.7,y:1)
 .shadow(color:.black.opacity(0.55),radius:2,x:1,y:2.5)
 .allowsHitTesting(false).accessibilityHidden(true)
 }
}
private struct Rail:View{
 @Environment(\.finishID) private var theme
 private var finish:Finish{Finish.all[theme]}
 var body:some View{
 Capsule().fill(.black).overlay(Capsule().strokeBorder(.linearGradient(colors:[.black,finish.rim],startPoint:.top,endPoint:.bottom),lineWidth:1.5)).shadow(color:finish.rim.opacity(0.9),radius:0.5,y:1)
 }
}
