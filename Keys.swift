import SwiftUI

/// What the keys of a style are made of: the long one that does the main thing, and the round ones that play.
/// Each goes with the knobs and buttons on the panels of its style.
struct Mould{
 enum Way{case cast,brushed}            // cast: Bakelite, enamel, lacquer; brushed: metal
 let id:Int,way:Way
 let top,low,ink:Color
 let trim:Color?                        // a thin line of another metal, a little inside the edge
 let pale:Bool,gloss:Double
 init(_ skin:Int){
  id=CaseStyle(skin).id
  func make(_ w:Way,_ a:Int,_ b:Int,_ i:Int,_ t:Int?,_ p:Bool,_ g:Double)->(Way,Color,Color,Color,Color?,Bool,Double){(w,Color(hex:a),Color(hex:b),Color(hex:i),t.map{Color(hex:$0)},p,g)}
  let v:(Way,Color,Color,Color,Color?,Bool,Double)
  switch id{
  case 1:v=make(.cast,0x256975,0x0e3d47,0xffe4ad,0xc89756,false,0.20)     // teal Bakelite, brass
  case 6:v=make(.cast,0x982433,0x4c0a14,0xffe3c0,0xc99a4e,false,0.20)     // wine Bakelite, brass
  case 7:v=make(.brushed,0xb9c3d1,0x738096,0x101a2e,nil,true,0.08)        // silver
  case 8:v=make(.brushed,0xdcb873,0x966c34,0x2c1808,nil,true,0.08)        // brass
  case 9:v=make(.cast,0xfbf4e6,0xdccaa8,0x5b3517,0xc79b48,true,0.30)      // china with a gold line
  case 10:v=make(.cast,0x23594a,0x0b2720,0xb9f7de,0xb08c4c,false,0.12)    // green lacquer, brass, luminous writing
  case 11:v=make(.cast,0xf3ebdf,0xcdbfac,0x2b1c12,nil,true,0.14)          // white plastic
  case 12:v=make(.cast,0x3a3536,0x151112,0xffdc8c,0xca9f50,false,0.20)    // black lacquer with gold
  case 13:v=make(.brushed,0xd2ebee,0x84b4bb,0x0f3038,nil,true,0.14)       // aluminium, cold as ice
  case 14:v=make(.brushed,0x6a655c,0x35322d,0xffebca,nil,false,0.05)      // graphite
  case 15:v=make(.cast,0xf3e6ca,0xcdb88f,0x3d1d10,0xb4663f,true,0.22)     // ivory enamel in copper
  default:v=make(.brushed,0xd2c7b9,0x92877a,0x241d17,nil,true,0.06)       // titanium
  }
  (way,top,low,ink,trim,pale,gloss)=v
 }
 /// The light on the edge: from above, and as wide below.
 func edge(_ down:Bool)->LinearGradient{
  LinearGradient(colors:down ? [.black.opacity(0.6),.black.opacity(0.25),.white.opacity(0.18)]:[.white.opacity(pale ? 0.8:0.34),.white.opacity(pale ? 0.16:0.06),.black.opacity(pale ? 0.34:0.55)],startPoint:.top,endPoint:.bottom)
 }
 /// Its surface, lit from above and nowhere quite even.
 @ViewBuilder var face:some View{
  ZStack{
   LinearGradient(stops:[.init(color:top,location:0),.init(color:top.mixed(low,0.42),location:0.5),.init(color:low,location:1)],startPoint:.top,endPoint:.bottom)
   if way == .brushed{Stock.sheet(3).resizable(resizingMode:.tile).interpolation(.high).saturation(0).contrast(1.5).blendMode(.softLight).opacity(pale ? 0.75:0.9)}
   LinearGradient(stops:[.init(color:.white.opacity(gloss),location:0),.init(color:.white.opacity(gloss*0.4),location:0.3),.init(color:.clear,location:0.62)],startPoint:.top,endPoint:.bottom)
   // wear in its true proportions: pulled along a wide key it would look like the grain of wood
   GeometryReader{g in Image(decorative:Stock.age(id,.deck),scale:1).resizable().interpolation(.high).aspectRatio(contentMode:.fill).frame(width:g.size.width,height:g.size.height).clipped()}
    .opacity(way == .cast ? 0.2:0.32)
  }
 }
 func writing<V:View>(_ v:V)->some View{v.foregroundStyle(ink).shadow(color:pale ? .white.opacity(0.55):.black.opacity(0.85),radius:0.4,y:pale ? 0.7:-0.6)}
}

private func id12(_ skin:Int)->Bool{CaseStyle(skin).id==12}
/// How each style writes on its keys: the letters of its panels, all of them in use in the sixties.
/// Titles of songs, names of files and whole sentences stay in the letters of the system.
struct Hand{
 let face:String,air:CGFloat   // air: between capitals, in parts of their height
 /// Words in small letters: how much larger, and the air between letters and between words. A fine or a narrow hand needs more of all three.
 var small:(size:CGFloat,air:CGFloat,gap:CGFloat){face.hasPrefix("Bodoni") ? (1.06,0.035,0.2):face.hasPrefix("DINCond") ? (1.18,0.045,0.06):(1,0,0)}
 let size:CGFloat,drop:CGFloat // for capitals one point high: the size, and how far down puts them in the middle of the line
 private static let all:[Int:Hand]={
  func h(_ f:String,_ a:CGFloat)->Hand{let t=NSFont(name:f,size:100) ?? .boldSystemFont(ofSize:100),c=t.capHeight;return Hand(face:t.fontName,air:a,size:100/c,drop:((t.ascender-t.descender)/2-(t.ascender-c/2))/c)}
  return [1:h("Superclarendon-Bold",0.05),3:h("DINAlternate-Bold",0.13),6:h("Copperplate-Bold",0.07),7:h("Avenir-Heavy",0.14),8:h("Rockwell-Bold",0.07),9:h("BodoniSvtyTwoITCTT-Bold",0.12),
   10:h("DINCondensed-Bold",0.14),11:h("HelveticaNeue-Bold",0.02),12:h("Optima-Bold",0.12),13:h("Futura-Medium",0.13),14:h("DINAlternate-Bold",0.13),15:h("GillSans-SemiBold",0.08)]
 }()
 static subscript(skin:Int)->Hand{all[CaseStyle(skin).id]!}
}
private struct KeyCap:EnvironmentKey{static let defaultValue:CGFloat=7.6}
extension EnvironmentValues{
 /// How high the capitals on a key are.
 var keyCap:CGFloat{get{self[KeyCap.self]}set{self[KeyCap.self]=newValue}}
}
/// A word on a key, or engraved beside one.
struct Word:View{
 let text:String
 var cap:CGFloat?
 private static func set(_ t:String,air:CGFloat,gap:CGFloat)->AttributedString{
  var a=AttributedString(t);if air != 0{a.kern=air};if gap != 0{for r in a.characters.indices where a.characters[r]==" "{a[r..<a.characters.index(after:r)].kern=air+gap}};return a
 }
 init(_ t:String,cap:CGFloat?=nil){text=t;self.cap=cap}
 @Environment(\.caseID) private var skin
 @Environment(\.keyCap) private var given
 var body:some View{
  let h=Hand[skin],caps=text==text.uppercased() && text.contains{$0.isLetter},c=(cap ?? given)*(caps ? 1:h.small.size),low=caps && CaseStyle(skin).id==11
  Text(Word.set(low ? text.lowercased():text,air:(caps ? (low ? 0:h.air):h.small.air)*c,gap:caps ? 0:h.small.gap*c)).font(.custom(h.face,fixedSize:h.size*c)).monospacedDigit().lineLimit(1).offset(y:h.drop*c)
 }
}
/// A low key of the dark stuff of the style, in a slot. What one can press stands up; what one can only read lies behind glass.
struct LowFace:View{
 var down=false,on=false
 @Environment(\.caseID) private var skin
 static let stuff=[1:0x1f3d43,3:0x3b3733,6:0x431820,7:0x202e4b,8:0x35261b,9:0x3f342a,10:0x1d372e,11:0x35281f,12:0x2b2728,13:0x263c46,14:0x33302d,15:0x40281e]
 var body:some View{
  let s=CaseStyle(skin),c=Color(hex:Self.stuff[s.id]!),shape=RoundedRectangle(cornerRadius:2.5)
  ZStack{
   if on{
    shape.fill(LinearGradient(colors:[Color(hex:0x0a0908),s.shade],startPoint:.top,endPoint:.bottom))
    shape.fill(RadialGradient(colors:[s.glow.opacity(0.22),.clear],center:.center,startRadius:0,endRadius:60))
   }else{
    shape.fill(LinearGradient(colors:[c.mixed(.white,0.1),c,c.mixed(.black,0.2)],startPoint:.top,endPoint:.bottom))
    shape.fill(LinearGradient(colors:[.white.opacity(0.045),.clear,.black.opacity(0.12)],startPoint:.leading,endPoint:.trailing))
   }
   shape.strokeBorder(LinearGradient(colors:down || on ? [.black.opacity(0.85),.black.opacity(0.3),.white.opacity(0.12)]:[s.sheen.opacity(0.42),s.sheen.opacity(0.07),.black.opacity(0.55)],startPoint:.top,endPoint:.bottom),lineWidth:0.8)
  }
  .overlay(alignment:.top){if down || on{LinearGradient(colors:[.black.opacity(0.5),.clear],startPoint:.top,endPoint:.bottom).frame(height:4).clipShape(shape)}}
  .compositingGroup().shadow(color:.black.opacity(down || on ? 0:0.85),radius:0.9,y:1.2).offset(y:down ? 0.7:0).allowsHitTesting(false)
 }
}
/// Keys of that kind, for a tray of glass around one or several of them.
struct LowKey:ButtonStyle{
 var on=false,side:CGFloat=11,height:CGFloat=31,wide=false,ink:Color?
 @Environment(\.caseID) private var skin
 @Environment(\.isEnabled) private var enabled
 func makeBody(configuration:Configuration)->some View{
  let s=CaseStyle(skin),down=configuration.isPressed
  configuration.label.foregroundStyle(on ? s.glow.mixed(.white,0.2):(ink ?? s.text).opacity(enabled ? 1:0.36)).shadow(color:on ? s.glow.opacity(0.5):.clear,radius:3)
  .padding(.horizontal,side).frame(maxWidth:wide ? .infinity:nil).frame(height:height).offset(y:down ? 0.7:0)
  .background(LowFace(down:down,on:on)).padding(2.5).contentShape(Rectangle())
 }
}
/// The lamp of a key that stays on.
struct KeyLamp:View{
 let on:Bool
 var side:CGFloat=5
 @Environment(\.caseID) private var skin
 var body:some View{
  let glow=CaseStyle(skin).glow
  ZStack{
   Circle().fill(LinearGradient(colors:[.black,Color(hex:0x4a443e)],startPoint:.top,endPoint:.bottom)).frame(width:side+2,height:side+2)
   Circle().fill(Color(hex:0x0e0b09))
   if on{Circle().fill(RadialGradient(colors:[glow.mixed(.white,0.75),glow,glow.mixed(.black,0.25)],center:UnitPoint(x:0.45,y:0.42),startRadius:0,endRadius:side*0.62)).shadow(color:glow.opacity(0.9),radius:2.4)}
  }.frame(width:side,height:side)
 }
}

/// A small lamp in a ring, in the light of the style.
struct Pilot:View{
 let glow:Color,power:Double
 var pale=false // in a light key the ring is dark all round, or the light would be lost
 var body:some View{
  ZStack{
   Circle().fill(LinearGradient(colors:pale ? [Color(hex:0x0c0a09),Color(hex:0x2b2622),Color(hex:0x5a524b)]:[.black.opacity(0.85),.black.opacity(0.35),.white.opacity(0.35)],startPoint:.top,endPoint:.bottom)).frame(width:pale ? 11:9.5,height:pale ? 11:9.5)
   Circle().fill(glow.mixed(.black,0.78)).frame(width:7,height:7)
   ZStack{
    Circle().fill(RadialGradient(colors:[glow.mixed(.white,0.72),glow,glow.mixed(.black,0.28)],center:UnitPoint(x:0.46,y:0.42),startRadius:0,endRadius:4.2)).frame(width:7,height:7)
     .shadow(color:glow.opacity(0.85),radius:2.6).shadow(color:glow.opacity(0.4),radius:6)
   }.opacity(power)
   Ellipse().fill(.white.opacity(0.34)).frame(width:2.4,height:1.3).offset(x:-1,y:-1.9)
  }.frame(width:11,height:11)
 }
}

/// The key that does the main thing. It lies in a slot of the case, with a lamp that says it is ready and breathes while it works.
struct MainKey:ButtonStyle{
 var hovered=false,ready=true,running=false
 @Environment(\.caseID) private var skin
 @Environment(\.accessibilityReduceMotion) private var reduced
 func makeBody(configuration:Configuration)->some View{
  let m=Mould(skin),down=configuration.isPressed,cap=RoundedRectangle(cornerRadius:2.5),slot=RoundedRectangle(cornerRadius:4),glow=CaseStyle(skin).glow
  let up=ready || running // out of use it lies level with the case, and its lamp is out
  return m.writing(configuration.label.font(.system(size:14,weight:.semibold)).environment(\.keyCap,9.4))
  .opacity(up ? 1:m.pale ? 0.72:id12(skin) ? 0.5:0.6)
  .padding(.horizontal,34).frame(maxWidth:.infinity,minHeight:35)
  .background{
   m.face.clipShape(cap)
   .overlay{if let t=m.trim{RoundedRectangle(cornerRadius:1.4).inset(by:2.6).stroke(LinearGradient(colors:[t.mixed(.white,0.18),t.mixed(.black,0.22),t],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:0.8).opacity(up ? 1:0.25)}}
   .overlay(alignment:.bottom){Rectangle().fill(.black.opacity(up && !down ? 0.3:0)).frame(height:1.8).clipShape(cap)} // the side of it, below
   .overlay(cap.strokeBorder(m.edge(down || !up),lineWidth:1).opacity(up ? 0.62:0.5))
   // the light comes from the left, so the edge does not shine the same all the way
   .overlay{if up && !down{cap.strokeBorder(m.edge(false),lineWidth:1).mask(LinearGradient(stops:[.init(color:.white.opacity(0.7),location:0),.init(color:.white,location:0.2),.init(color:.white.opacity(0.5),location:0.46),.init(color:.white.opacity(0.62),location:0.6),.init(color:.clear,location:1)],startPoint:.leading,endPoint:.trailing))}}
   .overlay(alignment:.top){if down{LinearGradient(colors:[.black.opacity(0.4),.clear],startPoint:.top,endPoint:.bottom).frame(height:6).clipShape(cap)}}
   .saturation(up ? 1:m.pale ? 0.8:0.45).brightness(up ? (running && hovered ? 0.03:0):(m.pale ? -0.13:-0.09))
   .animation(reduced ? nil:.easeInOut(duration:0.23),value:ready)
   .compositingGroup().shadow(color:.black.opacity(down ? 0.2:0.75),radius:down || !up ? 0.4:1.6,y:down || !up ? 0.4:1.8)
  }
  .overlay(alignment:.leading){
   TimelineView(.animation(minimumInterval:1.0/30,paused:!running || reduced)){c in
    Pilot(glow:glow,power:running ? (reduced ? 0.75:0.6-0.4*cos(c.date.timeIntervalSinceReferenceDate*2*Double.pi/1.65)):ready ? 1:0,pale:m.pale)
    .animation(reduced ? nil:.easeInOut(duration:0.23),value:ready)
   }.padding(.leading,13)
  }
  .offset(y:down ? 0.8:0).padding(2.5)
  .background(slot.fill(LinearGradient(colors:[.black,Color(hex:0x0a0908),CaseStyle(skin).shade],startPoint:.top,endPoint:.bottom)))
  .overlay(GlassEdge().allowsHitTesting(false))
  .shadow(color:CaseStyle(skin).sheen.opacity(0.32),radius:0.5,y:0.7)
  .contentShape(Rectangle()).animation(reduced ? nil:.easeOut(duration:0.07),value:down)
 }
}

/// Play, back and forward.
struct TransportKey:ButtonStyle{
 @Environment(\.caseID) private var skin
 var keyDown=false,sign:CGFloat=16.5
 @Environment(\.accessibilityReduceMotion) private var reduced
 func makeBody(configuration:Configuration)->some View{
  let down=configuration.isPressed || keyDown,m=Mould(skin)
  return m.writing(configuration.label.font(.system(size:sign,weight:.bold))).frame(width:40,height:40)
  .background{
   ZStack{
    if m.way == .brushed{ // turned on a lathe: the light lies across it as a fan, not the same on both sides
     let a=m.low.mixed(m.top,0.12),b=m.top.mixed(.white,m.pale ? 0.3:0.06),c=m.low.mixed(m.top,0.45),d=m.top
     Circle().fill(AngularGradient(stops:[.init(color:c,location:0),.init(color:a,location:0.07),.init(color:b,location:0.2),.init(color:c,location:0.33),.init(color:d,location:0.44),.init(color:a,location:0.56),.init(color:b,location:0.71),.init(color:c,location:0.85),.init(color:d,location:0.94),.init(color:c,location:1)],center:.center,angle:.degrees(-8)))
     Circle().fill(RadialGradient(colors:[.white.opacity(m.pale ? 0.14:0.05),.clear,.black.opacity(0.12)],center:.center,startRadius:0,endRadius:20))
    }else{ // cast, and a little hollow for the finger: dark above, light below
     Circle().fill(LinearGradient(colors:[m.top,m.top.mixed(m.low,0.5),m.low],startPoint:.top,endPoint:.bottom))
     Circle().inset(by:4.6).fill(LinearGradient(colors:[m.low.mixed(m.top,m.pale ? 0.42:0.2),m.top.mixed(m.low,0.45),m.pale ? m.top:m.top.mixed(m.low,0.3)],startPoint:.top,endPoint:.bottom)).blur(radius:1.5)
     Ellipse().fill(.white.opacity(m.gloss)).frame(width:22,height:4).offset(x:-1.5,y:-16.4).blur(radius:1.4)
    }
    if let t=m.trim{Circle().inset(by:3.1).stroke(AngularGradient(colors:[t,t.mixed(.white,0.28),t.mixed(.black,0.25),t,t.mixed(.white,0.14),t.mixed(.black,0.2),t],center:.center),lineWidth:0.9)}
    Circle().strokeBorder(m.edge(down),lineWidth:1)
   }.clipShape(Circle())
  }
  .brightness(down ? -0.04:0).scaleEffect(down ? 0.966:1).offset(y:down ? 1.8:0)
  .padding(2).background(.black,in:Circle())
  .shadow(color:CaseStyle(skin).sheen.opacity(0.6),radius:0.5,y:0.9).shadow(color:.black.opacity(0.6),radius:down ? 0:2,y:down ? 0:2)
  .animation(reduced ? nil:(down ? .easeOut(duration:0.055):.spring(duration:0.22,bounce:0.19)),value:down)
 }
}

/// A key with a light in it, like those on the panels: the one to press when one is done.
struct GlowKey:ButtonStyle{
 var size:CGFloat=10.5,height:CGFloat=29,side:CGFloat=14
 @Environment(\.caseID) private var skin
 func makeBody(configuration:Configuration)->some View{
  let glow=CaseStyle(skin).glow,down=configuration.isPressed,shape=RoundedRectangle(cornerRadius:Cap.radius)
  configuration.label.environment(\.keyCap,size*0.72).foregroundStyle(glow.mixed(.black,0.86))
  .shadow(color:.white.opacity(0.35),radius:0.3,y:0.6).padding(.horizontal,side).frame(height:height).fixedSize()
  .background{
   ZStack{
    glow.mixed(.black,0.2)
    // the lamp sits behind the middle, a little to the left
    EllipticalGradient(stops:[.init(color:glow.mixed(.white,0.42),location:0),.init(color:glow.mixed(.white,0.1),location:0.5),.init(color:glow.opacity(0),location:1)],center:UnitPoint(x:0.46,y:0.6),startRadiusFraction:0,endRadiusFraction:0.72)
    LinearGradient(stops:[.init(color:.white.opacity(0.24),location:0),.init(color:.clear,location:0.4),.init(color:.black.opacity(0.14),location:1)],startPoint:.top,endPoint:.bottom)
   }
  }
  .clipShape(shape).overlay(shape.strokeBorder(LinearGradient(colors:down ? [.black.opacity(0.5),.clear]:[.white.opacity(0.62),.white.opacity(0.08),.black.opacity(0.4)],startPoint:.top,endPoint:.bottom),lineWidth:1))
  .brightness(down ? -0.07:0).compositingGroup()
  .shadow(color:.black.opacity(down ? 0:0.7),radius:1.2,y:1.2)
  .offset(y:down ? 0.8:0).padding(1).background(RoundedRectangle(cornerRadius:Cap.radius+1).fill(.black.opacity(0.85)))
  .shadow(color:glow.opacity(0.18),radius:5).contentShape(Rectangle())
 }
}
extension CaseStyle{
 /// The light that catches on an edge: the colour of the metal of the style, not the same white everywhere.
 var sheen:Color{Color(hex:[0,0xd9b27a,0,0xffffff,0,0,0xdca872,0xd8e4f2,0xe3c39c,0xffffff,0xd2bd86,0xffe9d8,0xd4b06a,0xffffff,0xcfcac2,0xeeb692][id])}
 /// How strong it is: on black and dark leather less than on pale metal.
 var shine:Double{[3:0.95,9:0.95,13:0.95,11:0.8,7:0.72,8:0.66,15:0.72,1:0.62,10:0.6,6:0.62,12:0.5,14:0.5][id] ?? 0.9}
 /// The dim light in the frame where one chooses.
 var hall:[Color]{[shade.mixed(glow,0.13),shade.mixed(.black,0.42),shade.mixed(.black,0.76)]}
}
