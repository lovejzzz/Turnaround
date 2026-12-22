import ImageIO
import AppKit
import SwiftUI

let names=["Tungsten Silver","Blues Bakelite","Green Phosphor","Titanium Deck","Brass Gear","Obsidian","Wine Bakelite","Moon Phase","Walnut Slate","Bone China","Dive Gauge","Studio Orange","Black Kintsugi","Glacier Tape","Graphite Press","Copper Groove"]
let lamps=[0xffb543,0x372210,0xa2ff84,0xff5339,0xff952c,0xa1eaff,0x441d09,0xd3edff,0xffd493,0x482c18,0x9ffada,0xff7044,0xffdb8b,0x80eeff,0x201910,0xff9c65]
let glass:[CGPoint]=[.init(x:162,y:97),.init(x:154,y:100),.init(x:164,y:96),.init(x:156,y:98),.init(x:161,y:97),.init(x:165,y:98),.init(x:154.0,y:98.8),.init(x:156.5,y:98),.init(x:156.0,y:100),.init(x:155,y:100),.init(x:154.0,y:99.4),.init(x:156.5,y:99.2),.init(x:155,y:99.0),.init(x:155,y:98),.init(x:153.25,y:100),.init(x:155.5,y:98.6)]
private func instrumentImage(_ name:String)->NSImage{
 NSImage(contentsOf:Bundle.main.url(forResource:name,withExtension:"png",subdirectory:"dials")!)!
}
let faces:[NSImage]=["0","BlueMkII","2","TitaniumMkII","4","5","Studio01","Studio02","Studio03","Studio04","Studio05","Studio06","Studio07","Studio08","Studio09","Studio10"].map(instrumentImage)

struct SevenSegment:View{
 var speed:Int
 var lamp:Color
 var body:some View{
 Canvas{ctx,_ in
 let masks=[63,6,91,79,102,109,125,7,127,111]
 for (i,ch) in String(format:"%3d",speed).enumerated(){
 let mask=ch.wholeNumberValue.map{masks[$0]} ?? 0
 let x=CGFloat(i*49)
 for (j,pair) in [(4,0),(39,4),(39,40),(4,72),(0,40),(0,4),(4,36)].enumerated(){
 let horiz=[0,3,6].contains(j)
 let points:[CGPoint]=[.init(x:0,y:0),.init(x:3,y:-6.6),.init(x:27,y:-3.6),.init(x:31,y:0),.init(x:27,y:3.6),.init(x:4,y:3.6)]
 var path=Path()
 for (index,pt) in points.enumerated(){
 let v=CGPoint(x:x+CGFloat(pair.0)+(horiz ? pt.x:pt.y), y:4+CGFloat(pair.1)+(horiz ? pt.y:pt.x))
 if index==0{path.move(to:v)}else{path.addLine(to:v)}
 }
 path.closeSubpath();ctx.fill(path,with:.color(lamp.opacity(mask & (1<<j) != 0 ? 1:0.065)))
 }
 }
 }.frame(width:146,height:80)
 }
}

// Optical centres measured on 700 × 280 faceplates. The trim and pilot lamp
// belong to the chassis, while the cap and calibrated scale share one shaft.
private struct Shaft {
 let center:CGPoint
 let radius:CGFloat
 init(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat){
 center=CGPoint(x:x/1.4,y:y/1.4);radius=r/1.4
 }
 static let all=[Shaft(553,134,95),Shaft(544,134,98),Shaft(559,130,94),Shaft(552,134,104),Shaft(550,132,101),Shaft(563,134,99),Shaft(546,135,98),Shaft(552,137,106),Shaft(554,137,107),Shaft(546,136,97),Shaft(546,135,97),Shaft(551,136,105),Shaft(551,133,104),Shaft(554,136,107),Shaft(546,135,99),Shaft(553,136,107)]
 static func degrees(_ speed:Int)->Double{Double(speed-100)*(speed<100 ? 1.55:1.4)}
 static func speed(_ angle:Double)->Int{100+Int((angle/(angle<0 ? 1.55:1.4)).rounded())}
}
private struct DialDrag {
 let base:Int
 var last:Double?
 var angle:Double
 let circular:Bool
 init(_ speed:Int,offset:CGPoint,radius:CGFloat,fine:Bool){
 base=speed;angle=Shaft.degrees(speed)
 circular = !fine && hypot(offset.x,offset.y)>radius*0.56
 last=atan2(offset.y,offset.x)
 }
 mutating func update(offset:CGPoint,dx:Double,dy:Double,fine:Bool)->Int{
 if !circular{return base+Int(((abs(dx)>abs(dy) ? dx:dy)*(fine ? 0.2:1)).rounded())}
 if hypot(offset.x,offset.y)<5{last=nil;return Shaft.speed(angle)}
 let now=atan2(offset.y,offset.x),delta=now-(last ?? now)
 last=now
 angle=min(140,max(-139.5,angle+atan2(sin(delta),cos(delta))*180/Double.pi))
 return Shaft.speed(angle)
 }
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
private struct TitaniumWheel:View {
 let speed:Int
 private static let disc:Image={
 let image=instrumentImage("3")
 let source=image.cgImage(forProposedRect:nil,context:nil,hints:nil)!
 return Image(decorative:source.cropping(to:CGRect(x:670,y:50,width:304,height:304))!,scale:2)
 }()
 var body:some View{
 let shaft=Shaft.all[3],radius=shaft.radius
 ZStack{
 Circle().fill(Color(hex:0x211e1b)).shadow(color:.black.opacity(0.75),radius:3,y:2)
 Canvas{ctx,size in
 ctx.translateBy(x:radius,y:radius)
 for mark in [10,50,100,150,200]{
 var c=ctx
 c.rotate(by:.degrees(Shaft.degrees(mark)))
 c.fill(Path(CGRect(x:-0.65,y:2-radius,width:1.3,height:4)),with:.color(mark==100 ? fire:ivory))
 }
 }
 ZStack{
 Self.disc.resizable().interpolation(.high).clipShape(Circle())
 RoundedRectangle(cornerRadius:1.3).fill(.linearGradient(colors:[Color(hex:0x230f05),Color(hex:0xad300e),Color(hex:0xe65a24),Color(hex:0x461805)],startPoint:.leading,endPoint:.trailing))
 .frame(width:4.4,height:26)
 .overlay(RoundedRectangle(cornerRadius:1.3).strokeBorder(.black.opacity(0.64),lineWidth:0.7))
 .shadow(color:.white.opacity(0.84),radius:0.45,x:0.6,y:0.4)
 .shadow(color:.black.opacity(0.85),radius:0.5,x:-0.6,y:-0.4)
 .offset(y:-radius*0.67)
 }.frame(width:1.832*radius,height:1.832*radius)
 .rotationEffect(.degrees(Shaft.degrees(speed)))
 }.frame(width:2*radius,height:2*radius).position(shaft.center).allowsHitTesting(false)
 }
}
private struct EngravedWheel:View{
 let kind:Int
 let speed:Int
 var body:some View{
 let shaft=Shaft.all[kind],r=shaft.radius

 let light=[0,7,8,13].contains(kind)
 let ink=Color(hex:light ? 0x27180d:0xffe7b9)
 let accent=Color(hex:light ? 0x9e260b:0xff9a48)
 ZStack{
 Circle().fill(Color(hex:0x100e0c)).shadow(color:.black.opacity(0.68),radius:4,y:3)
 ZStack{
 Image(nsImage:faces[kind]).resizable().frame(width:500,height:200)
 .offset(x:250-shaft.center.x,y:100-shaft.center.y)
 .frame(width:2*r,height:2*r).clipShape(RotorProfile(kind:kind))
 Canvas{ctx,size in
 ctx.translateBy(x:r,y:r)
 for v in stride(from:10,through:200,by:5){
 var c=ctx
 c.rotate(by:.degrees(-Shaft.degrees(v)))
 let marked=v==10 || v%50==0
 let color=v==100 ? accent:ink
 let line:CGFloat=marked ? 2.2:(v%10==0 ? 1.25:0.82)
 let h:CGFloat=marked ? 8:(v%10==0 ? 6:3.5)
 c.fill(Path(roundedRect:CGRect(x:-line/2,y:-r*0.79,width:line,height:h),cornerRadius:0.45),with:.color(color))
 if marked{
 let number=Text(String(v)).font(.system(size:r*0.145,weight:.bold,design:.monospaced)).tracking(-0.45).foregroundColor(kind==12 ? Color.black:color)
 c.draw(number,at:CGPoint(x:0,y:-r*0.55))
 }
 }
 }.shadow(color:light ? .white.opacity(0.68):.black,radius:0.5,y:0.65)
 }.frame(width:2*r,height:2*r).rotationEffect(.degrees(Shaft.degrees(speed)))
 Circle().fill(.linearGradient(colors:[.white.opacity(0.09),.clear,.black.opacity(0.08)],startPoint:.topLeading,endPoint:.bottomTrailing))
 Path{path in
 path.move(to:CGPoint(x:0,y:0));path.addLine(to:CGPoint(x:7,y:0));path.addLine(to:CGPoint(x:7,y:7));path.addLine(to:CGPoint(x:3.5,y:16));path.addLine(to:CGPoint(x:0,y:7));path.closeSubpath()
 }.fill(.linearGradient(colors:[Color(hex:0x7c2108),Color(hex:0xffbf85),fire,Color(hex:0x75200c)],startPoint:.leading,endPoint:.trailing))
 .frame(width:7,height:16).shadow(color:.black,radius:1,y:1).offset(y:4-r)
 }.frame(width:2*r,height:2*r).position(shaft.center).allowsHitTesting(false)
 }
}
// Stored ids 0...5 belong to the first release. Keep them stable across updates.
private let catalogue=[6,7,8,9,10,11,12,13,14,15,1,3,0,2,4,5]
private let titlesOnGlass=["VARI  •  SPEED","T A P E    S P E E D","V A R I   S P E E D","S P E E D","V A R I    S P E E D","R A T E","TAPE SPEED","","TAPE RATE","VITESSE","VARI SPEED","SPEED","V A R I","PLAY RATE","TAPE SPEED","VARISPEED"]
private struct MoonSpeed:View{
 let speed:Int
 var body:some View{
 ZStack{
 Canvas{ctx,_ in
 for i in 0..<60{
 let r:CGFloat=i%4==0 ? 1.45:0.8
 ctx.fill(Path(ellipseIn:CGRect(x:CGFloat(8+i*79%226),y:CGFloat(12+i*i*53%91),width:r,height:r)),with:.color(.white.opacity(0.48)))
 }
 ctx.translateBy(x:122,y:190)
 var arc=Path()
 arc.addArc(center:.zero,radius:174,startAngle:.degrees(-129),endAngle:.degrees(-51),clockwise:false)
 ctx.stroke(arc,with:.color(Color(hex:0x93bcdb)),lineWidth:0.7)
 for v in stride(from:10,through:200,by:5){
 var c=ctx
 c.rotate(by:.degrees(Shaft.degrees(v)/3.55))
 let major=v%25==0 || v==10
 c.fill(Path(CGRect(x:-0.5,y:-177,width:major ? 1.6:0.7,height:major ? 9:4)),with:.color(Color(hex:0xc3dcfa)))
 if [50,100,150].contains(v){c.draw(Text(String(v)).font(.system(size:10,design:.monospaced)).foregroundColor(Color(hex:0xb4d0e8)),at:CGPoint(x:0,y:-159))}
 }
 ctx.rotate(by:.degrees(Shaft.degrees(speed)/3.55))
 ctx.fill(Path(CGRect(x:-1,y:-183,width:2,height:16)),with:.color(Color(hex:0xffbe6b)))
 ctx.fill(Path(ellipseIn:CGRect(x:-3,y:-186,width:6,height:6)),with:.color(Color(hex:0xffe0a7)))
 }
 HStack{
 Image(systemName:"moon.fill")
 Spacer()
 HStack(alignment:.firstTextBaseline,spacing:4){
 Text(String(speed)).font(Lettering[7].number(47))
 Text("%").font(.system(size:21))
 }.foregroundStyle(Color(hex:0xe7f6ff)).shadow(color:.cyan.opacity(0.45),radius:5)
 Spacer()
 Image(systemName:"sparkle")
 }.font(.system(size:21)).foregroundStyle(Color(hex:0xffe1ab)).padding(.horizontal,27).offset(y:19)
 }.frame(width:244,height:106)
 }
}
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
private struct SpeedGlass:View{
 let kind:Int
 let speed:Int
 var lamp:Color{Color(hex:lamps[kind])}
 var roman:Bool{[1,6,9].contains(kind)}
 var body:some View{
 if kind==7{MoonSpeed(speed:speed)}
 else{
 VStack(spacing:roman ? -2:4){
 Text(titlesOnGlass[kind]).font(.custom(Lettering[kind].face,fixedSize:Lettering[kind].size*1.58)).tracking(2).lineLimit(1).minimumScaleFactor(0.78).frame(width:236)
 if [0,3,8,11,13].contains(kind){
 HStack(alignment:.bottom,spacing:8){SevenSegment(speed:speed,lamp:lamp);Text("%").font(Lettering[kind].number(43))}
 .offset(x:speed<100 ? -19:0)
 }else if kind==14{
 HStack(spacing:2){
 ForEach(Array(String(format:"%3d",speed).enumerated()),id:\.offset){_,n in
 Text(String(n)).font(.system(size:61,weight:.bold,design:.monospaced)).frame(width:47,height:68)
 .background(LinearGradient(colors:[.black.opacity(0.23),.clear,.white.opacity(0.23),.black.opacity(0.15)],startPoint:.top,endPoint:.bottom))
 .overlay(Rectangle().fill(.black.opacity(0.16)).frame(height:1))
 }
 Text("%").font(.system(size:31,weight:.bold,design:.monospaced))
 }
 }else{
 HStack(alignment:.firstTextBaseline,spacing:6){
 Text(String(speed)).font(Lettering.byID[kind] == nil ? .system(size:81,weight:kind==4 ? .light:.semibold,design:kind==5 ? .rounded:.monospaced):Lettering[kind].number(kind==6 ? 74:81)).tracking(-3)
 Text("%").font(Lettering[kind].number(40))
 }.frame(height:80)
 }
 }.foregroundStyle(lamp).shadow(color:lamp.opacity(roman || kind==14 ? 0:0.68),radius:kind==4 ? 9:5)
 }
 }
}
private struct PanelKey:ButtonStyle{
 let kind:Int
 var selected=false
 @Environment(\.isEnabled) private var enabled
 func makeBody(configuration:Configuration)->some View{
 let f=Finish.all[kind],letter=Lettering[kind]
 let down=selected || configuration.isPressed
 return HStack(spacing:7){
 if selected{Circle().fill(CaseStyle(kind).glow).frame(width:5,height:5).shadow(color:CaseStyle(kind).glow,radius:4)}
 configuration.label.font(.custom(letter.face,fixedSize:max(11,letter.size*1.13))).tracking(0.35).lineLimit(1)
 }.foregroundStyle(down ? CaseStyle(kind).text:f.ink).padding(.horizontal,14).frame(height:30)
 .background{
 Plate().environment(\.caseID,kind)
 if down{RoundedRectangle(cornerRadius:5).fill(.linearGradient(colors:[.black,CaseStyle(kind).shade],startPoint:.top,endPoint:.bottom))}
 }
 .overlay(RoundedRectangle(cornerRadius:5).strokeBorder(down ? f.rim.opacity(0.75):.black.opacity(0.55),lineWidth:1))
 .offset(y:down ? 0.7:0).opacity(enabled ? 1:0.44)
 }
}
struct Hardware:View{
 @Environment(\.accessibilityReduceMotion) private var reduced
 let kind:Int
 let speed:Int
 let width:CGFloat
 var lamp:Color{Color(hex:lamps[kind])}
 var body:some View{
 ZStack(alignment:.topLeading){
 Image(nsImage:faces[kind]).resizable().frame(width:500,height:200)
 if kind==3{
 let delta=Double(speed-100)
 Circle().fill(.black.opacity(max(0,-delta/110))).frame(width:17,height:17)
 .overlay(Circle().fill(.radialGradient(colors:[.white,.orange,.red,.clear],center:.center,startRadius:0,endRadius:11)).shadow(color:.red,radius:9).opacity(max(0,delta/100)))
 .position(x:313,y:22).allowsHitTesting(false).animation(reduced ? nil:.easeOut(duration:0.18),value:speed)
 }
 SpeedGlass(kind:kind,speed:speed).position(glass[kind])
 if kind==3{TitaniumWheel(speed:speed)}else{EngravedWheel(kind:kind,speed:speed)}
 }.frame(width:500,height:200).clipped().clipShape(RoundedRectangle(cornerRadius:10))
 .scaleEffect(width/500,anchor:.center).frame(width:width,height:width*0.4)
 }
}
struct Dial:View{
 @ObservedObject var p:Player
 let wide:Bool
 @AppStorage("titaniumHardware") var kind=3
 @State var show=false
 @State private var drag:DialDrag?
 var width:CGFloat{wide ? 265:198}
 var body:some View{
 Hardware(kind:kind,speed:p.speed,width:width)
 .overlay{
 HStack(spacing:0){
 Button{show=true}label:{Color.clear.frame(width:width*0.61,height:width*0.4).contentShape(Rectangle())}.buttonStyle(.plain).help("Choose a speed panel").accessibilityLabel("Choose a speed panel · "+names[kind]+" · "+String(p.speed)+"%")
 PointerSurface{origin,pos,ended,clicks in
 if clicks>=2{p.rate(100);drag=nil;return}
 let shaft=Shaft.all[kind],scale=width/500
 let cx=shaft.center.x*scale-width*0.61,cy=shaft.center.y*scale
 let fine=NSEvent.modifierFlags.contains(.shift)
 var motion=drag ?? DialDrag(p.speed,offset:CGPoint(x:origin.x-cx,y:origin.y-cy),radius:shaft.radius*scale,fine:fine)
 let speed=motion.update(offset:CGPoint(x:pos.x-cx,y:pos.y-cy),dx:pos.x-origin.x,dy:origin.y-pos.y,fine:fine)
 if speed != p.speed{p.rate(speed)}
 drag=ended ? nil:motion
 }.frame(width:width*0.39,height:width*0.4).help("Turn the rim or drag the center to change speed · Hold ⇧ for fine control · Double-click for 100%").accessibilityLabel("Speed knob")
 }
 }
 .shadow(color:.black.opacity(0.6),radius:4,y:3)
 .popover(isPresented:$show){PanelPicker(p:p,mixerTab:false)}
 }
}
struct FaderBank:View{
 @ObservedObject var p:Player
 @AppStorage("mixerHardware") private var mixer=3
 @State private var show=false
 var body:some View{
 MixerFace(p:p,kind:mixer)
 .overlay(alignment:.leading){
 Button{show=true}label:{Color.clear.frame(width:82,height:94).contentShape(Rectangle())}
 .buttonStyle(.plain).help("Choose a volume and transpose panel").accessibilityLabel("Choose a volume and transpose panel · "+names[mixer])
 }
 .popover(isPresented:$show){PanelPicker(p:p,mixerTab:true)}
 }
}
private struct PanelPicker:View{
 @AppStorage("caseHardware") private var skin=3
 let p:Player
 @State var mixerTab:Bool
 @AppStorage("mixerHardware") var mixer=3
 @AppStorage("titaniumHardware") var dial=3
 var current:Int{mixerTab ? mixer:dial}
 func choose(_ id:Int){
 if mixerTab{mixer=id}else{dial=id}
 }
 func match(){let selected=current;mixer=selected;dial=selected}
 var body:some View{
 VStack(spacing:14){
 HStack(spacing:5){
 Button("Speed"){mixerTab=false}.buttonStyle(PanelKey(kind:skin,selected:!mixerTab)).accessibilityAddTraits(mixerTab ? []:.isSelected)
 Button("Volume & Transpose"){mixerTab=true}.buttonStyle(PanelKey(kind:skin,selected:mixerTab)).accessibilityAddTraits(mixerTab ? .isSelected:[])
 Spacer()
 Button("Use for Both",action:match).buttonStyle(PanelKey(kind:skin)).disabled(dial==mixer).help("Use this style for both panels")
 }
 ScrollView{
 LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:10),count:mixerTab ? 2:3),spacing:14){
 ForEach(catalogue.indices,id:\.self){index in
 let id=catalogue[index]
 let active=id==current
 let tint=CaseStyle(skin).glow
 Button{choose(id)}label:{
 VStack(alignment:.leading,spacing:5){
 Group{
 if mixerTab{
 MixerFace(p:p,kind:id).fixedSize().scaleEffect(0.47).frame(width:263.2,height:49.82)
 }else{Hardware(kind:id,speed:100,width:174)}
 }.allowsHitTesting(false).overlay(RoundedRectangle(cornerRadius:4).strokeBorder(active ? tint:.clear,lineWidth:2))
 Text(String(format:"%02d   ",index+1)+names[id]).font(.system(size:12,weight:.medium)).foregroundStyle(active ? tint:.white)
 }.contentShape(Rectangle())
 }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected:[])
 }
 }.padding(.vertical,4)
 }.frame(height:390)
 }.frame(width:560).padding(16).background(CaseStyle(skin).shade).environment(\.colorScheme,.dark)
 }
}
let ivory=Color(hex:0xf9dec1), fire=Color(hex:0xff6745), carbon=Color(hex:0x241e19)
let brush:NSImage = {
 let w=640,h=512
 let b=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:h,bitsPerSample:8,samplesPerPixel:3,hasAlpha:false,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:w*3,bitsPerPixel:24)!
 let bytes=b.bitmapData!
 var seed:UInt32=91
 func noise()->Double{seed=1664525 &* seed &+ 1013904223;return Double(seed)/4294967296-0.5}
 for y in 0..<h{
 let line=noise()*8
 var v=0.0
 for x in 0..<w{
 v=v*0.94+noise()*6
 let c=Int(139+line+v+noise()*16)
 for i in 0..<3{bytes[(y*w+x)*3+i]=UInt8(clamping:c)}
 }
 }
 let image=NSImage(size:NSSize(width:w/2,height:h/2));image.addRepresentation(b);return image
}()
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
 var shade:Color{Color(hex:[0,0x0b2428,0,0x191715,0,0,0x2d0d10,0x0d192c,0x27190f,0x2b231c,0x0e2420,0x281b15,0x1e101d,0x122633,0x1b1a18,0x2e1913][id])}
}
private struct Etch:ViewModifier{
 @Environment(\.caseID) var id
 func body(content:Content)->some View{
 let f=Finish.all[id]
 content.foregroundStyle(f.ink).shadow(color:f.light ? .white.opacity(0.45):.black.opacity(0.85),radius:0.45,y:0.65)
 }
}
private struct Recess:View{
 @Environment(\.caseID) var id
 var body:some View{
 LinearGradient(colors:[Color(hex:0x080807),id==3 ? Color(hex:0x201e1c):CaseStyle(id).shade],startPoint:.topLeading,endPoint:.bottomTrailing)
 }
}
struct StyleKnob:View{
 @AppStorage("caseHardware") private var id=3
 @State private var open=false
 @State private var hover=false
 var body:some View{
 let skin=CaseStyle(id)
 Button{open.toggle()}label:{
 ZStack{
 Circle().fill(skin.shade).frame(width:32,height:32)
 .overlay(Circle().strokeBorder(Finish.all[skin.id].rim.opacity(0.65),lineWidth:0.7))
 ForEach(-5...5,id:\.self){n in
 Capsule().fill(skin.text).frame(width:1,height:n%5==0 ? 3:1.6).offset(y:-13.5).rotationEffect(.degrees(Double(n)*27))
 }
 let shaft=Shaft.all[skin.id]
 let scale=11.5/shaft.radius
 ZStack{
 Circle().fill(.black)
 Image(nsImage:faces[skin.id]).resizable().interpolation(.high).frame(width:500*scale,height:200*scale)
 .offset(x:(250-shaft.center.x)*scale,y:(100-shaft.center.y)*scale)
 .frame(width:23,height:23).clipShape(RotorProfile(kind:skin.id))
 Capsule().fill(skin.id==3 ? fire:skin.text).frame(width:1.5,height:5.5)
 .overlay(Capsule().stroke(.black.opacity(0.75),lineWidth:0.6)).offset(y:-7.5)
 }.frame(width:23,height:23).shadow(color:.black,radius:1,y:1).allowsHitTesting(false)
 .rotationEffect(.degrees(hover ? 12:0))
 .animation(.easeInOut(duration:0.2),value:hover)
 .animation(.easeInOut(duration:0.24),value:id)
 }.frame(width:38,height:38).contentShape(Rectangle())
 }.buttonStyle(.plain).onHover{hover=$0}.help("Choose a style").accessibilityLabel("Style knob · Choose a style")
 .popover(isPresented:$open,arrowEdge:.bottom){CasePicker()}
 }
}
private struct CasePicker:View{
 private static let racks:[NSImage]=(1...12).map{ n in
 guard let url=Bundle.main.url(forResource:"Rack"+String(n),withExtension:"png",subdirectory:"dials"),
 let src=CGImageSourceCreateWithURL(url as CFURL,nil),
 let cg=CGImageSourceCreateThumbnailAtIndex(src,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:540] as CFDictionary) else{return NSImage(size:NSSize(width:176,height:80))}
 return NSImage(cgImage:cg,size:NSSize(width:cg.width,height:cg.height))
 }
 @AppStorage("caseHardware") var id=3
 @AppStorage("mixerHardware") var mixer=3
 @AppStorage("titaniumHardware") var dial=3
 func apply(_ i:Int){
 id=i;mixer=i;dial=i
 if let scene=styleFilms[i]{NotificationCenter.default.post(name:.styleFilmChosen,object:scene)}
 }
 var body:some View{
 VStack(alignment:.leading,spacing:12){
 HStack{Text("Style").font(.headline);Spacer();Text("You can still change each panel").font(.caption).foregroundStyle(.secondary)}
 LazyVGrid(columns:Array(repeating:GridItem(.fixed(178)),count:3),spacing:11){
 ForEach(0..<12,id:\.self){n in
 let i=catalogue[n]
 Button{apply(i)}label:{
 VStack(alignment:.leading,spacing:5){
 Image(nsImage:Self.racks[n]).resizable().interpolation(.high).scaledToFit()
 .frame(width:176,height:80).background(.black).clipShape(RoundedRectangle(cornerRadius:6))
 .overlay(RoundedRectangle(cornerRadius:6).strokeBorder(id==i ? Color(hex:0xffac7c):.clear,lineWidth:2))
 HStack{Text(String(format:"%02d  ",n+1)+names[i]);Spacer();if id==i{Image(systemName:(mixer==i && dial==i) ? "checkmark":"slider.horizontal.3")}}
 .font(.system(size:11,weight:.medium)).foregroundStyle(id==i ? Color(hex:0xffac7c):.white)
 }.frame(width:176).contentShape(Rectangle())
 }.buttonStyle(.plain).accessibilityAddTraits(id==i ? .isSelected:[])
 }
 }
 }.padding(14).background(Color(hex:0x1c1917)).environment(\.colorScheme,.dark)
 }
}
/// The metal of the panels, and the light on it.
struct Metal:View{
 @Environment(\.caseID) private var id
 var body:some View{
 if id==3{
 LinearGradient(colors:[0x998471,0xd1bdab,0xf3dfc7,0xc5af99,0xb19c8b,0xe7d4bd,0xcbb8a5,0xa28d7c].map{Color(hex:$0)},startPoint:.leading,endPoint:.trailing)
 .overlay(Image(nsImage:brush).resizable(resizingMode:.tile).blendMode(.overlay).opacity(0.83))
 }else{
 ZStack{
 Canvas{ctx,size in
 guard let tile=MixerShell.grain[id] else{return}
 let surface=ctx.resolve(tile)
 let h:CGFloat=id==15 ? 90:150
 let w=h*surface.size.width/surface.size.height
 for y in 0..<Int(ceil(size.height/h)){
 for x in 0..<Int(ceil(size.width/w)){
 var g=ctx
 g.translateBy(x:CGFloat(x+x%2)*w,y:CGFloat(y+y%2)*h)
 g.scaleBy(x:x%2==0 ? 1:-1,y:y%2==0 ? 1:-1)
 g.draw(surface,in:CGRect(x:0,y:0,width:w+0.35,height:h+0.35))
 }
 }
 }
 Color.black.opacity(id==15 ? 0.09:0.02)
 }
 }
 }
}
struct Rim:View{
 var bottom:CGFloat=6
 var shape:UnevenRoundedRectangle{UnevenRoundedRectangle(topLeadingRadius:6,bottomLeadingRadius:bottom,bottomTrailingRadius:bottom,topTrailingRadius:6,style:.continuous)}
 var body:some View{shape.strokeBorder(.linearGradient(colors:[.white.opacity(0.95),.black.opacity(0.3),.black.opacity(0.76)],startPoint:.top,endPoint:.bottom),lineWidth:1.2)}
}
struct Plate:View{
 var bottom:CGFloat=6
 var body:some View{
 let rim=Rim(bottom:bottom)
 ZStack{
 Metal()
 LinearGradient(colors:[.white.opacity(0.16),.clear,.black.opacity(0.12)],startPoint:.top,endPoint:.bottom)
 }.clipShape(rim.shape).overlay(rim)
 .shadow(color:.black.opacity(0.85),radius:2,y:2).allowsHitTesting(false)
 }
}
struct GlassEdge:View{
 var radius:CGFloat=4
 var body:some View{RoundedRectangle(cornerRadius:radius).strokeBorder(.linearGradient(colors:[.black,.black.opacity(0.7),.white.opacity(0.34)],startPoint:.top,endPoint:.bottom),lineWidth:1)}
}
extension View{
 func glassPanel(_ radius:CGFloat=4)->some View{
 self.background(Recess().clipShape(RoundedRectangle(cornerRadius:radius)))
 .overlay(GlassEdge(radius:radius).allowsHitTesting(false))
 .shadow(color:.white.opacity(0.32),radius:0.5,y:0.7)
 }
 func engraved()->some View{self.modifier(Etch())}
}
struct TransportKey:ButtonStyle{
 @Environment(\.caseID) private var id
 var keyDown=false
 @Environment(\.accessibilityReduceMotion) private var reduced
 func makeBody(configuration:Configuration)->some View{
 let pressed=configuration.isPressed || keyDown
 return configuration.label.font(.system(size:15,weight:.bold)).foregroundStyle(carbon).frame(width:40,height:40)
 .background(AngularGradient(colors:[0x9a8775,0xfff1d9,0xaf9b85,0xe8d6c2,0x9b8674,0xffefd9,0xa99682,0xf5e3ce,0x9a8775].map{Color(hex:$0)},center:.center),in:Circle())
 .overlay(Circle().fill(CaseStyle(id).glow.opacity(id==3 ? 0:0.21)).allowsHitTesting(false))
 .overlay(Circle().strokeBorder(.white.opacity(0.45),lineWidth:1)).scaleEffect(pressed ? 0.966:1)
 .offset(y:pressed ? 1.8:0)
 .padding(2).background(.black,in:Circle()).shadow(color:.white.opacity(0.75),radius:0.5,y:1).shadow(color:.black.opacity(0.6),radius:pressed ? 0:2,y:pressed ? 0:2).animation(reduced ? nil:(pressed ? .easeOut(duration:0.055):.spring(duration:0.22,bounce:0.19)),value:pressed)
 }
}
struct MiniGain:View{
 @AppStorage("mixerHardware") private var mixer=3
 @ObservedObject var p:Player
 @State var open=false
 var body:some View{
 Button{open=true}label:{Image(systemName:p.volume==0 ? "speaker.slash.fill":"speaker.wave.2.fill").foregroundStyle(ivory).frame(width:24,height:26)}.buttonStyle(.plain).help("Playback volume").accessibilityLabel("Playback volume").popover(isPresented:$open){GainStrip(p:p).background(MixerShell(kind:mixer)).environment(\.finishID,mixer).padding(8).background(carbon)}
 }
}
func prepareStudioSurfaces(){
 DispatchQueue.global(qos:.utility).async{
 _ = Chassis.wide
 prepareStudioDisc()
 }
}
private struct Chassis:View{
 // Reuse the speed face's machined edges and grain at its original pixel density.
 static func plate(_ width:Int,original:Bool=false)->Image{
 let src=instrumentImage("3").cgImage(forProposedRect:nil,context:nil,hints:nil)!
 let w=src.width,h=src.height
 let space=CGColorSpaceCreateDeviceRGB()
 let input=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
 input.draw(src,in:CGRect(x:0,y:0,width:w,height:h))
 let pixels=input.data!.assumingMemoryBound(to:UInt8.self)
 let output=CGContext(data:nil,width:width,height:h,bitsPerComponent:8,bytesPerRow:width*4,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
 let dst=output.data!.assumingMemoryBound(to:UInt8.self)
 // Estimate broad reflections from the clear strip, retaining grain and edge contrast.
 func fade(_ n:Double)->Double{min(1,max(0,n))}
 let correction=(0..<w).map{x -> Double in
 var sum=0
 for y in 10..<39{sum+=Int(pixels[4*(y*w+x)+1])}
 return (183-Double(sum)/29)*0.78
 }
 let copies=width>1000 ? 4:2
 for x in 0..<width{
 let edge=min(x,width-1-x)
 let phase=Double(x)*Double(copies)/Double(width)
 let t=abs(phase.truncatingRemainder(dividingBy:2)-1)
 let u=Int((1-t)*412)+48
 let lift=original ? correction[x]*fade(Double(x-51)/36)*fade(Double(567-x)/60):correction[u]
 for y in 0..<h{
 let border=min(y,h-1-y)
 let blend=min(1.0,max(0.0,Double(edge-49)/54))
 let corner=min(1.0,max(0.0,Double(59-border)/11))
 let side=min(1.0,max(0.0,Double(23-edge)/14))
 let direct=max(side,corner*(1-blend))
 let v=border<44 ? y:8+((y*13+y/31)%34)
 let sample=border<59 ? 54:min(23,edge)
 let a=4*(y*w+(original ? x:min(edge,w-1)))
 let b=4*(y*w+sample)
 let c=4*(v*w+u)
 let d=4*(y*width+x)
 let top=fade(Double(56-y)/12),bottom=fade(Double(y-342)/16)
 let relief=original ? max(top,bottom):blend
 let tone=lift*relief*fade(Double(border-3)/6)
 for k in 0..<4{
 let base=Double(pixels[c+k])*blend+Double(pixels[b+k])*(1-blend)
 let raw=original ? Double(pixels[a+k]):base*(1-direct)+Double(pixels[a+k])*direct
 dst[d+k]=UInt8(clamping:Int((raw+(k==3 ? 0:tone)).rounded()))
 }
 }
 }
 return Image(decorative:output.makeImage()!,scale:2)
 }
 static let wide=plate(2200)
 static let mini=plate(696)
 var body:some View{
 GeometryReader{g in
 (g.size.width>300 ? Self.wide:Self.mini).resizable().clipShape(RoundedRectangle(cornerRadius:5.3)).shadow(color:.black.opacity(0.65),radius:3,y:2)
 }.allowsHitTesting(false)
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
 .init(0x281711,0x190e0b,0xffae79,0xffe2be,0x6c3921,true)]
}
private struct FinishKey:EnvironmentKey{static let defaultValue=3}
private extension EnvironmentValues{
 var finishID:Int{get{self[FinishKey.self]}set{self[FinishKey.self]=newValue}}
}
private struct MixerShell:View{
 let kind:Int
 private static let stock=[2,11,5,12,3,7,1,2,3,4,5,6,7,8,9,10]
 private static let plates=(1...11).map{ n -> NSImage in
 let url=Bundle.main.url(forResource:"Bank"+String(n),withExtension:"png",subdirectory:"dials")!
 let src=CGImageSourceCreateWithURL(url as CFURL,nil)!
 let cg=CGImageSourceCreateThumbnailAtIndex(src,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:1024] as CFDictionary)!
 return NSImage(cgImage:cg,size:NSSize(width:106*CGFloat(cg.width)/CGFloat(cg.height),height:106))
 }
 static let grain:[Int:Image]=Dictionary(uniqueKeysWithValues:catalogue.prefix(12).filter{$0 != 3}.map{ i in
 let src=plates[stock[i]-1].cgImage(forProposedRect:nil,context:nil,hints:nil)!
 let box=CGRect(x:0,y:0,width:src.width,height:src.height)
 return (i,Image(decorative:src.cropping(to:box.insetBy(dx:box.width*0.09,dy:box.height*0.12))!,scale:2))
 })
 var body:some View{
 if kind==3{Chassis()}
 else if kind==0{Chassis().overlay(Color.black.opacity(0.65),in:RoundedRectangle(cornerRadius:5))}
 else{
 let image=Self.plates[Self.stock[kind]-1]
 Image(nsImage:image).resizable(capInsets:EdgeInsets(top:0,leading:image.size.width*0.09,bottom:0,trailing:image.size.width*0.09))

 .overlay(Color.black.opacity([8,10,12,14].contains(kind) ? 0.18:0))
 .clipShape(RoundedRectangle(cornerRadius:5.3)).shadow(color:.black.opacity(0.65),radius:3,y:2).allowsHitTesting(false)
 }
 }
}
private struct Legend:View{
 @Environment(\.finishID) private var theme
 private var finish:Finish{Finish.all[theme]}
 let title:String
 let value:String
 var body:some View{
 VStack(spacing:3){
 Text(title).tracking(Lettering[theme].tracking).font(Lettering[theme].label).lineLimit(1).minimumScaleFactor(0.8)
 Text(value).font(Lettering[theme].number(17)).lineLimit(1).minimumScaleFactor(0.85)
 }.foregroundStyle(finish.ink).shadow(color:(finish.light ? Color.white:Color.black).opacity(0.65),radius:0.35,y:0.75)
 }
}
private struct MixerFace:View{
 @ObservedObject var p:Player
 let kind:Int
 var body:some View{
 HStack(spacing:12){
 GainStrip(p:p)
 Rectangle().fill(.black.opacity(0.45)).frame(width:1,height:83).shadow(color:.white,radius:0.4,x:1)
 PitchStrip(p:p)
 }.padding(.trailing,18).background(MixerShell(kind:kind)).environment(\.finishID,kind)
 }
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
struct GainStrip:View{
 @Environment(\.finishID) private var theme
 private var finish:Finish{Finish.all[theme]}
 @ObservedObject var p:Player
 var body:some View{
 let value=p.volume
 HStack(spacing:2){
 Legend(title:"VOLUME",value:"\(value)%").frame(width:65)
 ZStack{
 Rail().frame(width:7,height:84).offset(x:-11)
 Canvas{ctx,_ in
 for i in 0...20{
 let y=47-CGFloat(i-10)*3.6
 let w:CGFloat=i%5==0 ? 8:4
 ctx.fill(Path(CGRect(x:46,y:y,width:w,height:1)),with:.color(finish.ink))
 if i%5==0{ctx.draw(Text(String(i*5)).font(Lettering[theme].number(9.5)).foregroundColor(finish.ink),at:CGPoint(x:56,y:y),anchor:.leading)}
 }
 }
 GraphiteCap(horizontal:false).offset(x:-11,y:36-CGFloat(value)*0.72)
 }.frame(width:76,height:94)
 .overlay(PointerSurface{_,pos,_,clicks in p.setVolume(clicks>=2 ? 100:Int(((83-pos.y)/0.72).rounded()))})
 .help("Drag up or down to change the volume · Double-click for 100%")
 .accessibilityElement(children:.ignore).accessibilityLabel("Volume").accessibilityValue("\(value)%")
 .accessibilityAdjustableAction{direction in p.setVolume(value+(direction == .increment ? 1:-1))}
 }.frame(width:177,height:106)
 }
}
private struct TuningScale:View{
 @Environment(\.finishID) private var theme
 private var finish:Finish{Finish.all[theme]}
 let position:CGFloat
 var body:some View{
 let shape=RoundedRectangle(cornerRadius:3)
 Canvas{ctx,_ in
 for i in -24...24{
 let x=170+CGFloat(i)*6.5
 let h:CGFloat=i%6==0 ? 10:(i%2==0 ? 7:5)
 ctx.fill(Path(CGRect(x:x-0.35,y:23-h,width:0.7,height:h)),with:.color(finish.scale))
 if i%12==0{ctx.draw(Text(String(i/2)).font(Lettering[theme].number(9.5)).foregroundColor(finish.scale),at:CGPoint(x:x+(i==0 ? 5:0),y:8))}
 }
 }.frame(width:340,height:27)
 .background(LinearGradient(colors:[finish.glass.opacity(0.55),finish.glass,finish.glass,finish.glass.opacity(0.83)],startPoint:.top,endPoint:.bottom))
 .overlay{
 Rectangle().fill(.linearGradient(colors:[finish.accent.opacity(0.7),finish.accent,finish.accent.opacity(0.8)],startPoint:.leading,endPoint:.trailing))
 .frame(width:1.8,height:25).shadow(color:.black.opacity(0.44),radius:0.7,x:1.4,y:0.5).offset(x:position)
 }
 .overlay(LinearGradient(colors:[.black.opacity(0.32),.white.opacity(0.16),.clear,.clear,.black.opacity(0.12)],startPoint:.top,endPoint:.bottom))
 .clipShape(shape).overlay(shape.strokeBorder(.black.opacity(0.8))).shadow(color:.white,radius:0.6,y:1)
 }
}
struct PitchStrip:View{
 @Environment(\.finishID) private var theme
 private var finish:Finish{Finish.all[theme]}
 @ObservedObject var p:Player
 @State private var grab:CGFloat?
 var semitoneText:String{"\(p.semitones) semitone"+(abs(p.semitones)==1 ? "":"s")}
 var body:some View{
 let position=CGFloat(p.semitones)*13
 VStack(spacing:5){
 VStack(spacing:3){
 ZStack{
 Rail().frame(width:324,height:7)
 GraphiteCap(horizontal:true).offset(x:position)
 }.frame(width:340,height:35)
 TuningScale(position:position)
 }
 .overlay(PointerSurface{origin,pos,ended,clicks in
 let dx=origin.x-170-position
 let shift=grab ?? ((origin.y<35 && abs(dx)<=21) ? dx:0)
 grab=ended ? nil:shift
 p.transpose(clicks>=2 ? 0:Int(((pos.x-170-shift)/13).rounded()))
 }).help("Drag left or right to transpose · Double-click for the original key")
 .accessibilityElement(children:.ignore).accessibilityLabel("Transpose").accessibilityValue(semitoneText)
 .accessibilityAdjustableAction{direction in p.transpose(p.semitones+(direction == .increment ? 1:-1))}
 HStack(spacing:10){
 Button{p.transpose(0)}label:{
 HStack(spacing:7){
 Text("TRANSPOSE").tracking(Lettering[theme].tracking).font(Lettering[theme].label)
 Text(p.semitones==0 ? "0":String(format:"%+d",p.semitones)).font(Lettering[theme].number(14)).frame(width:30)
 Text("ST").tracking(Lettering[theme].tracking).font(Lettering[theme].label)
 }.foregroundStyle(finish.ink).shadow(color:(finish.light ? Color.white:Color.black).opacity(0.65),radius:0.3,y:0.7)
 }.buttonStyle(.plain).help("Back to the original key").accessibilityLabel("Transpose \(semitoneText), click to reset")
 }.frame(width:340)
 }.frame(height:106)
 }
}
