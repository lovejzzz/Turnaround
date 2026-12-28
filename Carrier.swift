import AppKit
import SwiftUI

// What the song lies on in the display. Every style brings the carrier that belongs to it; a click changes it.
enum Carrier:Int,CaseIterable{
 case record,single,shellac,reel,cassette,minidisc,cd
 static let key="carrier" // -1: the one that belongs to the style
 var name:String{["LP","45 Single","78 Shellac","Tape Reel","Cassette","MiniDisc","CD"][rawValue]}
 static func own(_ skin:Int)->Carrier{
  switch skin{
  case 1,9:return .shellac
  case 3,13:return .cassette
  case 6:return .single
  case 7,12:return .cd
  case 8,10:return .reel
  case 11:return .minidisc
  default:return .record
  }
 }
 static func of(_ saved:Int,_ skin:Int)->Carrier{Carrier(rawValue:saved) ?? own(skin)}
 /// The one in the display now.
 static var now:Carrier{let d=UserDefaults.standard;return of(d.object(forKey:key) as? Int ?? -1,CaseStyle(d.object(forKey:"caseHardware") as? Int ?? 3).id)}
 var next:Carrier{Carrier(rawValue:(rawValue+1)%Carrier.allCases.count)!}
 var round:Bool{self != .cassette && self != .minidisc}
 /// Measured in the height of the place it lies in.
 var width:CGFloat{self == .cassette ? 1.26:1}
 /// Where the cover is.
 func cover(in r:CGRect)->(CGRect,CGFloat){
  let s=r.height
  if self == .cassette{let h=s*0.8;return (CGRect(x:r.midX-r.width*0.4,y:r.midY-h/2+h*0.07,width:r.width*0.8,height:h*0.18),s*0.02)}
  let side=s*[0.474,0.53,0.36,0.34,0,0.42,0.62][rawValue]
  return (CGRect(x:r.midX-side/2,y:r.midY-side/2,width:side,height:side),side/2)
 }
}

/// The colours of a carrier in one of the styles.
private struct Dye{
 let body:Color,metal:Color,glow:Color,ink:Color
 let clear:Bool // one looks into the case
 let plastic:Color // the plastic of a cassette
 init(_ skin:Int){
  let s=CaseStyle(skin)
  body=Color(hex:[1:0x1b5560,3:0xa89f94,6:0x8e1626,7:0x2b4794,8:0x6a4024,9:0xe6d8bb,10:0x2c6a51,11:0xf4701c,12:0x1d1917,13:0x8cc9e4,14:0x3a3a3b,15:0xcc7d5e][s.id] ?? 0x3a3a3b)
  metal=s.metal;glow=s.glow;ink=s.text;clear=[7,11,13].contains(s.id)
  plastic=s.id==13 ? Color(hex:0x74c3c8):body
 }
}

/// Grooves in black or coloured plastic. Drawn once for every kind and style, at the size of the screen's own pixels.
private enum Pressing{
 private static var made=[String:NSImage]()
 static func disc(_ c:Carrier,_ skin:Int,_ points:Int)->NSImage{
  // shellac is dull and coarse; the small records of the wine style are red, as the first ones were
  let base:SIMD3<Double>,gloss:Double,pitch:Double,label:Double
  switch c{
  case .shellac:base=[1:SIMD3(6,17,20),9:SIMD3(50,29,17),6:SIMD3(38,8,10),15:SIMD3(46,22,14),10:SIMD3(12,26,20)][skin] ?? SIMD3(20,16,13);gloss=0.62;pitch=1.5;label=0.36
  case .single:base=[6:SIMD3(112,8,20),11:SIMD3(170,62,8),13:SIMD3(58,112,134),7:SIMD3(16,30,84),10:SIMD3(10,54,38),15:SIMD3(120,56,36)][skin] ?? .zero;gloss=1;pitch=2.72;label=0.53
  default:base=skin==15 ? SIMD3(104,46,27):.zero;gloss=1;pitch=2.72;label=0.477
  }
  let key="\(c.rawValue) \(base) \(points)"
  if let done=made[key]{return done}
  let image=render(points,base,gloss,pitch,label);made[key]=image;return image
 }
 private static func render(_ points:Int,_ base:SIMD3<Double>,_ gloss:Double,_ pitch:Double,_ label:Double)->NSImage{
  let n=points*2
  let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:n*4,bitsPerPixel:32)!
  let pixels=rep.bitmapData!
  let R=Double(points)
  for y in 0..<n{
   for x in 0..<n{
    var rgb=SIMD3<Double>.zero
    var count=0
    for j in 0..<3{for i in 0..<3{
     let dx=(Double(x)+(Double(i)+0.5)/3-R)/R
     let dy=(Double(y)+(Double(j)+0.5)/3-R)/R
     let r=hypot(dx,dy)
     if r>1{continue}
     count+=1
     let a=atan2(dy,dx),u=a+0.92
     let d=abs(cos(u))
     let warm=pow(d,21)*0.56+pow(d,165)*0.37+pow(d,4)*0.18
     let side=pow(abs(sin(u+0.23)),48)*0.22
     let spill=0.8-0.2*dy
     let light=(warm*spill+side)*gloss
     let phase=r*R*pitch+0.34*sin(45*r)+0.23*sin(89*r)
     let cut=0.55+0.32*cos(phase)+0.13*sin(phase*2)
     let band=1+0.14*sin(109*r)+0.07*cos(167*r)
     var l=7+cut*12+(37+cut*88)*light*band
     // the bands between the songs; a 78 and a single have one song only
     let bands=pitch>2 && label<0.5 && ((0.638...0.661).contains(r) || (0.774...0.793).contains(r) || (0.907...0.925).contains(r))
     if r<label+0.053 || bands || r>0.956{l=5+light*24}
     if abs(r-label-0.04)<0.006 || abs(r-0.947)<0.005{l=16+light*94}
     if r>0.970{l=6+max(0,cos((r-0.979)*168))*(30+light*103-18*dy)}
     if r<label{l=6}
     let hue=max(0,-dy)*0.12,shine=0.72+cut*0.3+light*0.5
     rgb+=SIMD3(l*(0.96+hue),l,l*(1.07-hue))+base*shine
    }}
    let k=(y*n+x)*4
    for c in 0..<3{pixels[k+c]=UInt8(clamping:Int(rgb[c]/9))}
    pixels[k+3]=UInt8(count*255/9)
   }
  }
  let image=NSImage(size:NSSize(width:points,height:points))
  image.addRepresentation(rep);return image
 }
}
func prepareStudioDisc(){let c=Carrier.now;if [.record,.single,.shellac].contains(c){_=Pressing.disc(c,CaseStyle(UserDefaults.standard.object(forKey:"caseHardware") as? Int ?? 3).id,98)}}

private struct Art:View{
 let image:NSImage?
 var body:some View{
  ZStack{
   if let art=image{Image(nsImage:art).resizable().interpolation(.high).scaledToFill().id(ObjectIdentifier(art)).transition(.opacity)}
   else{Color(hex:0xb13b22);Image(systemName:"music.note").font(.system(size:16,weight:.black)).foregroundStyle(ivory)}
  }
 }
}
/// The cover as a round label that turns.
private struct RoundCover:View{
 let art:NSImage?,side:CGFloat,angle:Double
 var body:some View{
  Art(image:art).frame(width:side,height:side).clipShape(Circle()).rotationEffect(.degrees(angle))
  .overlay(Circle().strokeBorder(ivory.opacity(0.48),lineWidth:0.65))
  .overlay(Circle().inset(by:1.5).stroke(.black.opacity(0.4),lineWidth:0.6))
 }
}
private struct Spindle:View{
 let size:CGFloat
 var body:some View{
  Circle().fill(.black).frame(width:size*0.079,height:size*0.079).shadow(color:.black,radius:1,y:0.6)
  Circle().fill(LinearGradient(colors:[.white,ivory,Color(hex:0x796b5a),ivory],startPoint:.topLeading,endPoint:.bottomTrailing)).frame(width:size*0.055,height:size*0.055)
 }
}
/// A ring with teeth on its inside, as in a cassette, or three wide openings, as in a reel.
private struct Wheel:Shape{
 var teeth=6
 func path(in r:CGRect)->Path{
  let c=CGPoint(x:r.midX,y:r.midY),R=r.width/2
  var p=Path();p.addEllipse(in:r)
  if teeth==3{
   p.addEllipse(in:r.insetBy(dx:R*0.91,dy:R*0.91))
   for i in 0..<3{
    let a=Double(i)*120-90,h=43.0
    var w=Path()
    w.addArc(center:c,radius:R*0.85,startAngle:.degrees(a-h),endAngle:.degrees(a+h),clockwise:false)
    w.addArc(center:c,radius:R*0.46,startAngle:.degrees(a+h*0.72),endAngle:.degrees(a-h*0.72),clockwise:true)
    w.closeSubpath();p.addPath(w)
   }
  }else{
   var w=Path()
   for i in 0..<teeth{
    let a=Double(i)*360/Double(teeth)
    for (d,q) in [(-9.0,0.40),(9.0,0.40),(14.0,0.66),(360/Double(teeth)-14,0.66)]{
     let t=(a+d)*Double.pi/180,z=CGPoint(x:c.x+R*q*cos(t),y:c.y+R*q*sin(t))
     if w.isEmpty{w.move(to:z)}else{w.addLine(to:z)}
    }
   }
   w.closeSubpath();p.addPath(w)
  }
  return p
 }
}
/// Tape wound on a hub.
private struct Pack:View{
 let radius:CGFloat
 var body:some View{
  Circle().fill(RadialGradient(stops:(0...12).map{.init(color:Color(hex:$0%2==0 ? 0x35241b:0x46301f),location:Double($0)/12)},center:.center,startRadius:0,endRadius:radius))
  .overlay(Circle().fill(AngularGradient(colors:[.white.opacity(0.16),.clear,.clear,.white.opacity(0.13),.clear,.clear,.white.opacity(0.16)],center:.center,angle:.degrees(-50))))
  .overlay(Circle().strokeBorder(.black.opacity(0.6),lineWidth:0.6)).frame(width:radius*2,height:radius*2)
 }
}
private func sheen(_ c:Color)->AngularGradient{
 AngularGradient(stops:[.init(color:c.mixed(.white,0.72),location:0),.init(color:c.mixed(.black,0.22),location:0.14),.init(color:c.mixed(.white,0.2),location:0.27),.init(color:c.mixed(.black,0.34),location:0.40),.init(color:c.mixed(.white,0.62),location:0.52),.init(color:c.mixed(.black,0.2),location:0.66),.init(color:c.mixed(.white,0.16),location:0.78),.init(color:c.mixed(.black,0.32),location:0.9),.init(color:c.mixed(.white,0.72),location:1)],center:.center,angle:.degrees(-52))
}
extension Color{
 func mixed(_ other:Color,_ part:Double)->Color{
  guard let a=NSColor(self).usingColorSpace(.sRGB),let b=NSColor(other).usingColorSpace(.sRGB) else{return self}
  let k=CGFloat(part);return Color(.sRGB,red:a.redComponent+(b.redComponent-a.redComponent)*k,green:a.greenComponent+(b.greenComponent-a.greenComponent)*k,blue:a.blueComponent+(b.blueComponent-a.blueComponent)*k)
 }
}
/// The shining side of a CD. The light stays where it is while the disc turns.
private struct Rainbow:View{
 let base:Color
 var body:some View{
  let c:[Color]=[0xff5f6d,0xffc65c,0x8dff8a,0x58d7ff,0x9b7bff].map{Color(hex:$0)}
  let clear=Color.white.opacity(0)
  ZStack{
   Circle().fill(sheen(base))
   Circle().fill(AngularGradient(stops:[.init(color:clear,location:0.02),.init(color:c[0],location:0.06),.init(color:c[1],location:0.09),.init(color:c[2],location:0.12),.init(color:c[3],location:0.15),.init(color:c[4],location:0.18),.init(color:clear,location:0.23),
    .init(color:clear,location:0.50),.init(color:c[4],location:0.55),.init(color:c[3],location:0.58),.init(color:c[2],location:0.61),.init(color:c[1],location:0.64),.init(color:c[0],location:0.67),.init(color:clear,location:0.72),.init(color:clear,location:1.02)],center:.center,angle:.degrees(-52))).opacity(0.62)
   Circle().strokeBorder(.white.opacity(0.75),lineWidth:0.8)
  }
 }
}
/// The back half of a cassette and what is fixed in it: rollers, the pad at the heads, the ribs.
private struct Bed:View,Equatable{
 let skin:Int,w:CGFloat,h:CGFloat
 static func ==(a:Bed,b:Bed)->Bool{a.skin==b.skin && a.w==b.w && a.h==b.h}
 var body:some View{
  let c=Dye(skin).plastic,m=Dye(skin).metal
  ZStack{
   Stock.sheet(skin).resizable(resizingMode:.tile).opacity(0.55).background(c)
   LinearGradient(colors:[c.mixed(.black,0.1).opacity(0.6),c.mixed(.black,0.62).opacity(0.9)],startPoint:.top,endPoint:.bottom)
   // the bay for the heads
   Path{p in p.move(to:CGPoint(x:w*0.25,y:h));p.addLine(to:CGPoint(x:w*0.28,y:h*0.83));p.addLine(to:CGPoint(x:w*0.72,y:h*0.83));p.addLine(to:CGPoint(x:w*0.75,y:h));p.closeSubpath()}.fill(.black.opacity(0.3))
   Path{p in p.move(to:CGPoint(x:w*0.44,y:h*0.925));p.addQuadCurve(to:CGPoint(x:w*0.56,y:h*0.925),control:CGPoint(x:w*0.5,y:h*0.885))}.stroke(Color(hex:0xd9a45c),lineWidth:0.9)
   RoundedRectangle(cornerRadius:0.5).fill(Color(hex:0xb98a63)).frame(width:w*0.055,height:h*0.032).position(x:w/2,y:h*0.925)
   ForEach([0.118,0.882],id:\.self){x in // rollers
    ZStack{Circle().fill(LinearGradient(colors:[.white,Color(hex:0xb9bfc0)],startPoint:.topLeading,endPoint:.bottomTrailing));Circle().fill(m.mixed(.black,0.35)).padding(h*0.027)}
    .frame(width:h*0.088,height:h*0.088).shadow(color:.black.opacity(0.6),radius:0.5,y:0.5).position(x:w*x,y:h*0.87)
   }
  }.frame(width:w,height:h)
 }
}
/// The front half, which one looks through: frosted, clear in the window, with screws in the corners as the panels have them.
private struct Shell:View,Equatable{
 let skin:Int,w:CGFloat,h:CGFloat
 static func ==(a:Shell,b:Shell)->Bool{a.skin==b.skin && a.w==b.w && a.h==b.h}
 var body:some View{
  let d=Dye(skin),c=d.plastic,win=RoundedRectangle(cornerRadius:h*0.085)
  let ww=w*0.70,wh=h*0.40,edge=LinearGradient(colors:[.white.opacity(0.9),.white.opacity(0.2),.black.opacity(0.45)],startPoint:.top,endPoint:.bottom)
  ZStack{
   LinearGradient(stops:[.init(color:c.mixed(.white,0.35).opacity(0.16),location:0),.init(color:c.mixed(.white,0.2).opacity(0.09),location:0.5),.init(color:c.mixed(.white,0.1).opacity(0.12),location:1)],startPoint:.top,endPoint:.bottom)
   .mask{ZStack{Rectangle();win.frame(width:ww,height:wh).position(x:w/2,y:h*0.52).blendMode(.destinationOut)}.compositingGroup()}
   // a soft light across the frosted plastic
   LinearGradient(stops:[.init(color:.white.opacity(0),location:0.18),.init(color:.white.opacity(0.09),location:0.3),.init(color:.white.opacity(0),location:0.46)],startPoint:.topLeading,endPoint:.bottomTrailing)
   win.strokeBorder(LinearGradient(colors:[.black.opacity(0.55),.white.opacity(0.55)],startPoint:.top,endPoint:.bottom),lineWidth:0.8).frame(width:ww,height:wh).position(x:w/2,y:h*0.52)
   ForEach(0..<7,id:\.self){i in Rectangle().fill(.white.opacity(0.75)).frame(width:0.6,height:h*(i==3 ? 0.055:0.035)).position(x:w*(0.5+Double(i-3)*0.022),y:h*0.685)}
   // the wall of the case, seen from the front
   RoundedRectangle(cornerRadius:h*0.04).strokeBorder(c.mixed(.white,0.7).opacity(0.55),lineWidth:0.6).padding(h*0.028)
   RoundedRectangle(cornerRadius:h*0.06).strokeBorder(edge,lineWidth:1)
   ForEach(0..<4,id:\.self){i in
    ZStack{
     Circle().fill(LinearGradient(colors:[Color(hex:0xe9e4da),Color(hex:0x8b867d),Color(hex:0x55514b)],startPoint:.topLeading,endPoint:.bottomTrailing))
     Circle().strokeBorder(.black.opacity(0.55),lineWidth:0.5)
     Group{Capsule().frame(width:h*0.05,height:0.9);Capsule().frame(width:0.9,height:h*0.05)}.foregroundStyle(.black.opacity(0.8)).rotationEffect(.degrees(Double(i)*31+12))
    }.frame(width:h*0.085,height:h*0.085).shadow(color:.black.opacity(0.5),radius:0.5,y:0.4).position(x:i%2==0 ? w*0.043:w*0.957,y:i<2 ? h*0.068:h*0.932)
   }
  }.frame(width:w,height:h)
 }
}
private struct Hub:View{
 let radius:CGFloat,angle:Double
 var body:some View{
  ZStack{
   Circle().fill(Color(hex:0x0e1112)).padding(radius*0.3)
   Wheel().fill(LinearGradient(colors:[.white,Color(hex:0xd7dcda),Color(hex:0xa9b1b0)],startPoint:.topLeading,endPoint:.bottomTrailing),style:FillStyle(eoFill:true))
   .overlay{ // where the tape is clamped: it shows that the hub turns
    Path{p in p.move(to:CGPoint(x:radius*1.72,y:radius*0.72));p.addLine(to:CGPoint(x:radius*1.98,y:radius*0.8));p.addLine(to:CGPoint(x:radius*1.98,y:radius*1.2));p.addLine(to:CGPoint(x:radius*1.72,y:radius*1.28));p.closeSubpath()}.fill(.black.opacity(0.42))
   }.rotationEffect(.degrees(angle))
  }.frame(width:radius*2,height:radius*2).shadow(color:.black.opacity(0.55),radius:0.8,y:0.6)
 }
}
/// Tape on a hub of a cassette. No winding is quite even, so one sees it go round.
private struct Winding:View{
 let radius:CGFloat,angle:Double
 var body:some View{
  let brown=Color(hex:0x3f281b)
  ZStack{
   Circle().fill(RadialGradient(stops:(0...16).map{.init(color:$0%2==0 ? brown:brown.mixed(.white,[0.07,0.13,0.05,0.1][$0/2%4]),location:Double($0)/16)},center:.center,startRadius:0,endRadius:radius))
   ZStack{ // turns
    Circle().trim(from:0.05,to:0.4).stroke(.white.opacity(0.13),lineWidth:0.5).padding(radius*0.2)
    Circle().trim(from:0.5,to:0.78).stroke(.black.opacity(0.25),lineWidth:0.5).padding(radius*0.36)
    Circle().trim(from:0.62,to:0.95).stroke(.white.opacity(0.11),lineWidth:0.5).padding(radius*0.08)
   }.rotationEffect(.degrees(angle))
   Circle().fill(AngularGradient(colors:[.white.opacity(0.09),.clear,.white.opacity(0.07),.clear,.white.opacity(0.09)],center:.center,angle:.degrees(-52))) // the light stays
   Circle().strokeBorder(LinearGradient(colors:[Color(hex:0x9a7355),Color(hex:0x2a1a11)],startPoint:.top,endPoint:.bottom),lineWidth:0.7)
  }.frame(width:radius*2,height:radius*2).shadow(color:.black.opacity(0.5),radius:1.2,y:1)
 }
}
/// The thicker part at the bottom of a cassette.
private struct Foot:Shape{
 func path(in r:CGRect)->Path{Path{p in p.move(to:CGPoint(x:r.minX,y:r.maxY));p.addLine(to:CGPoint(x:r.minX+r.width*0.048,y:r.minY));p.addLine(to:CGPoint(x:r.maxX-r.width*0.048,y:r.minY));p.addLine(to:CGPoint(x:r.maxX,y:r.maxY));p.closeSubpath()}}
}
private struct Cassette:View{
 let skin:Int,art:NSImage?,w:CGFloat,h:CGFloat,at:Double,length:Double
 @Environment(\.accessibilityReduceMotion) private var reduced
 var body:some View{
  let y=h*0.52,xl=w*0.2875,xr=w*0.7125,least=w*0.088,most=w*0.222
  // what leaves one hub arrives on the other: the area of the tape stays the same, and each hub turns as its winding asks
  let played=length>0 ? min(1,max(0,at/length)):0
  let left=sqrt(most*most+(least*least-most*most)*played),right=sqrt(least*least+(most*most-least*least)*played)
  let turn=reduced ? 0:200*max(length,1)/Double(most-least) // about 200 degrees a second on the way
  let al = -Double(most-left)*turn,ar = -Double(right-least)*turn
  let shape=RoundedRectangle(cornerRadius:h*0.06)
  ZStack{
   Bed(skin:skin,w:w,h:h).equatable()
   // the tape on its way from one side to the other, along the heads
   let way=Path{p in p.move(to:CGPoint(x:xl-left,y:y));p.addLine(to:CGPoint(x:w*0.089,y:h*0.865));p.addQuadCurve(to:CGPoint(x:w*0.122,y:h*0.92),control:CGPoint(x:w*0.089,y:h*0.92));p.addLine(to:CGPoint(x:w*0.878,y:h*0.92));p.addQuadCurve(to:CGPoint(x:w*0.911,y:h*0.865),control:CGPoint(x:w*0.911,y:h*0.92));p.addLine(to:CGPoint(x:xr+right,y:y))}
   way.stroke(Color(hex:0x2c1b12),lineWidth:1.5)
   way.stroke(Color(hex:0x7a5238),lineWidth:0.6)
   Winding(radius:left,angle:al).position(x:xl,y:y);Winding(radius:right,angle:ar).position(x:xr,y:y)
   Hub(radius:w*0.078,angle:al).position(x:xl,y:y);Hub(radius:w*0.078,angle:ar).position(x:xr,y:y)
   Shell(skin:skin,w:w,h:h).equatable()
   // one cover: its upper end on the label, its lower end on the foot, and the tape where the middle would be
   let cover=Art(image:art).frame(width:w*0.8,height:w*0.8),label=RoundedRectangle(cornerRadius:h*0.025)
   cover.frame(width:w*0.8,height:h*0.205,alignment:.top).clipShape(label)
   .overlay(LinearGradient(colors:[.white.opacity(0.25),.clear],startPoint:.top,endPoint:.center).clipShape(label))
   .overlay(label.strokeBorder(.white.opacity(0.55),lineWidth:0.6)).shadow(color:.black.opacity(0.4),radius:0.8,y:0.6).position(x:w/2,y:h*0.172)
   cover.frame(width:w*0.63,height:h*0.2,alignment:.bottom).clipShape(Foot())
   .overlay(LinearGradient(colors:[.white.opacity(0.25),.clear],startPoint:.top,endPoint:.center).clipShape(Foot()))
   .overlay(Foot().stroke(.white.opacity(0.55),lineWidth:0.6)).shadow(color:.black.opacity(0.4),radius:0.8,y:-0.3).position(x:w/2,y:h*0.87)
   ForEach([0.30,0.39,0.61,0.70],id:\.self){x in Circle().fill(.black.opacity(0.78)).overlay(Circle().strokeBorder(.white.opacity(0.45),lineWidth:0.5)).frame(width:h*0.06).position(x:w*x,y:h*0.9)}
  }.frame(width:w,height:h).clipShape(shape)
 }
}
private struct Mini:View{
 let skin:Int,art:NSImage?,s:CGFloat,angle:Double
 var body:some View{
  let d=Dye(skin),w=s*0.98,h=s*0.93,shape=UnevenRoundedRectangle(topLeadingRadius:s*0.035,bottomLeadingRadius:s*0.035,bottomTrailingRadius:s*0.08,topTrailingRadius:s*0.035)
  ZStack{
   shape.fill(.black.opacity(0.55))
   Rainbow(base:d.metal.mixed(.white,0.3)).frame(width:s*0.84,height:s*0.84)
   RoundCover(art:art,side:s*0.42,angle:angle)
   Circle().fill(d.metal).frame(width:s*0.11).overlay(Circle().strokeBorder(.black.opacity(0.5),lineWidth:0.6))
   // the case, with the disc behind it
   shape.fill(LinearGradient(colors:[d.body.mixed(.white,0.35),d.body,d.body.mixed(.black,0.25)],startPoint:.topLeading,endPoint:.bottomTrailing)).opacity(d.clear ? 0.44:0.6)
   .mask{ZStack{Rectangle();Circle().frame(width:s*0.42).blendMode(.destinationOut)}.compositingGroup()}
   Circle().strokeBorder(d.body.mixed(.white,0.4).opacity(0.85),lineWidth:0.8).frame(width:s*0.44)
   // the metal shutter
   RoundedRectangle(cornerRadius:s*0.015).fill(LinearGradient(colors:[d.metal.mixed(.white,0.55),d.metal.mixed(.black,0.1),d.metal.mixed(.white,0.3),d.metal.mixed(.black,0.3)],startPoint:.top,endPoint:.bottom))
   .overlay(alignment:.leading){Capsule().fill(.black.opacity(0.4)).frame(width:1.2,height:h*0.3).padding(.leading,s*0.045)}
   .overlay(RoundedRectangle(cornerRadius:s*0.015).strokeBorder(.black.opacity(0.35),lineWidth:0.6))
   .frame(width:s*0.21,height:h*0.52).offset(x:w/2-s*0.105)
   Path{p in p.move(to:CGPoint(x:w*0.05,y:h*0.1));p.addLine(to:CGPoint(x:w*0.12,y:h*0.1));p.addLine(to:CGPoint(x:w*0.085,y:h*0.05));p.closeSubpath()}.fill(d.ink.opacity(0.85))
   Text("MD").font(.system(size:s*0.085,weight:.black)).italic().foregroundStyle(d.ink.opacity(0.9)).position(x:w*0.12,y:h*0.92)
   shape.strokeBorder(LinearGradient(colors:[.white.opacity(0.75),.white.opacity(0.1),.black.opacity(0.5)],startPoint:.top,endPoint:.bottom),lineWidth:0.9)
  }.frame(width:w,height:h)
 }
}
private struct Spool:View{
 let skin:Int,art:NSImage?,s:CGFloat,angle:Double,played:Double
 var body:some View{
  let d=Dye(skin),m=d.metal,full=s*0.455,empty=s*0.24
  ZStack{
   Circle().fill(m.mixed(.black,0.72))
   Pack(radius:sqrt(full*full+(empty*empty-full*full)*played))
   // the light stays, the openings turn
   Circle().fill(sheen(m)).mask{Wheel(teeth:3).fill(style:FillStyle(eoFill:true)).rotationEffect(.degrees(angle))}
   .shadow(color:.black.opacity(0.75),radius:0.8,y:0.9)
   Circle().strokeBorder(LinearGradient(colors:[.white.opacity(0.8),.black.opacity(0.45)],startPoint:.top,endPoint:.bottom),lineWidth:0.9)
   RoundCover(art:art,side:s*0.34,angle:angle)
   Circle().fill(.black.opacity(0.9)).frame(width:s*0.09)
   ForEach(0..<3,id:\.self){i in Capsule().fill(.black.opacity(0.9)).frame(width:s*0.022,height:s*0.07).offset(y:-s*0.05).rotationEffect(.degrees(Double(i)*120+angle))}
  }.frame(width:s,height:s)
 }
}
private struct Compact:View{
 let skin:Int,art:NSImage?,s:CGFloat,angle:Double
 var body:some View{
  let d=Dye(skin),base=skin==12 || skin==1 || skin==9 ? Color(hex:0xe2b04a):skin==15 ? Color(hex:0xd99068):Color(hex:0xc4ccd6)
  ZStack{
   Rainbow(base:base)
   RoundCover(art:art,side:s*0.62,angle:angle)
   Circle().fill(sheen(base.mixed(.white,0.25))).frame(width:s*0.27).opacity(0.92)
   Circle().strokeBorder(.black.opacity(0.35),lineWidth:0.6).frame(width:s*0.27)
   Circle().strokeBorder(.white.opacity(0.7),lineWidth:0.6).frame(width:s*0.19)
   Circle().fill(Color(hex:0x0b0b0c)).frame(width:s*0.125).overlay(Circle().strokeBorder(d.metal.opacity(0.7),lineWidth:0.6))
  }.frame(width:s,height:s)
 }
}
struct Medium:View{
 let kind:Carrier,skin:Int
 let artwork:NSImage?
 let size:CGFloat,angle:Double
 /// Where the song is: the tape goes from one side to the other.
 let at:Double,length:Double
 private var played:Double{length>0 ? min(1,max(0,at/length)):0}
 private func grooves()->some View{Image(nsImage:Pressing.disc(kind,skin,size>80 ? 98:78)).resizable().interpolation(.high)}
 var body:some View{
  ZStack{
   switch kind{
   case .record,.shellac:
    grooves();RoundCover(art:artwork,side:size*(kind == .record ? 0.474:0.36),angle:angle);Spindle(size:size)
   case .single:
    grooves();RoundCover(art:artwork,side:size*0.53,angle:angle)
    // the wide hole, with the star that makes it fit a thin spindle
    Circle().fill(Color(hex:0x0b0b0c)).frame(width:size*0.235)
    ZStack{
     Circle().strokeBorder(CaseStyle(skin).glow,lineWidth:size*0.022).frame(width:size*0.225,height:size*0.225)
     ForEach(0..<3,id:\.self){i in Capsule().fill(CaseStyle(skin).glow).frame(width:size*0.034,height:size*0.1).offset(y:-size*0.055).rotationEffect(.degrees(Double(i)*120))}
     Circle().fill(CaseStyle(skin).glow).frame(width:size*0.085)
    }.rotationEffect(.degrees(angle))
    Circle().fill(.black).frame(width:size*0.036)
   case .reel:Spool(skin:skin,art:artwork,s:size,angle:angle,played:played)
   case .cassette:Cassette(skin:skin,art:artwork,w:size*kind.width,h:size*0.8,at:at,length:length)
   case .minidisc:Mini(skin:skin,art:artwork,s:size,angle:angle)
   case .cd:Compact(skin:skin,art:artwork,s:size,angle:angle)
   }
  }.frame(width:size*kind.width,height:size).shadow(color:.black.opacity(0.9),radius:2,y:1.4)
 }
}
/// The carrier in the display. Turned by hand it scratches; a click lets it drop out, and the next one comes down.
struct Tray:View{
 @ObservedObject var player:Player
 let size:CGFloat,skin:Int
 @AppStorage(Carrier.key) private var saved = -1
 @State private var last=CGPoint.zero
 @State private var down=false
 @State private var held=false
 @Environment(\.accessibilityReduceMotion) private var reduced
 private func put(_ c:Carrier){withAnimation(reduced ? nil:.timingCurve(0.3,0,0.2,1,duration:0.42)){saved=c.rawValue}}
 private func hand(_ from:CGPoint,_ p:CGPoint,_ ended:Bool,_ side:CGSize){
  let at=CGPoint(x:p.x-(side.width-side.height)/2,y:p.y) // measured from the middle
  if !down,!ended{
   down=true;held=false
   DispatchQueue.main.asyncAfter(deadline:.now()+0.22){if down,!held{held=true;player.scratch(last,side:side.height,ended:false)}} // a hand on it stops it
  }
  last=at
  if !held,hypot(p.x-from.x,p.y-from.y)>=3{held=true}
  if held{player.scratch(at,side:side.height,ended:ended)}
  else if ended,down{put(Carrier.of(saved,skin).next)}
  if ended{down=false;held=false}
 }
 var body:some View{
  let kind=Carrier.of(saved,skin)
  ZStack{
   Medium(kind:kind,skin:skin,artwork:player.image,size:size,angle:player.discAngle,at:player.at,length:player.duration)
   .id(kind).transition(.asymmetric(insertion:.offset(y:-size-9),removal:.offset(y:size+9)))
  }.frame(width:size*kind.width,height:size)
  .clipShape(Rectangle().inset(by:-4)) // as high as the display
  .overlay{GeometryReader{box in PointerSurface{from,p,ended,_ in hand(from,p,ended,box.size)}.help(kind.name+" · Click to change it, drag it to scratch")}}
  .choices(Carrier.allCases.map{c in Deed(title:c.name,icon:"",on:c==kind){put(c)}})
  .accessibilityElement(children:.ignore).accessibilityLabel("The song is on").accessibilityValue(kind.name).accessibilityAddTraits(.isButton).accessibilityAction{put(kind.next)}
  .animation(reduced ? nil:.easeInOut(duration:0.26),value:player.image)
 }
}
