import SwiftUI

/// The four screws of a panel, as they are in its picture. A click on one turns it out a little and opens the choice of panels.
struct Screw{
 let x:CGFloat,y:CGFloat,r:CGFloat
 init(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat){self.x=x;self.y=y;self.r=r}
 /// Measured on the speed panels, 500 x 200.
 static let faces:[[Screw]]=[
  [.init(11.5,10.5,7.2),.init(488.0,10.7,7.2),.init(11.6,187.0,7.2),.init(488.0,187.0,7.2)],
  [.init(13.1,18.7,4.8),.init(486.3,18.5,5.2),.init(13.5,180.3,5.2),.init(486.7,180.3,5.2)],
  [.init(12.8,13.1,7.0),.init(486.7,13.1,7.0),.init(12.8,185.2,7.0),.init(486.7,185.0,7.2)],
  [.init(11.8,11.5,5.9),.init(487.8,11.6,5.9),.init(11.8,187.0,6.1),.init(487.8,187.2,6.1)],
  [.init(11.1,11.5,7.0),.init(489.1,11.3,7.0),.init(10.2,187.4,6.7),.init(489.3,187.0,7.2)],
  [.init(11.3,11.8,6.7),.init(488.9,11.8,6.8),.init(11.8,187.2,6.8),.init(488.9,187.2,6.8)],
  [.init(14.1,15.2,7.4),.init(485.4,15.0,7.2),.init(14.2,182.9,7.4),.init(485.0,183.1,7.4)],
  [.init(12.2,11.5,7.0),.init(487.6,11.8,7.0),.init(12.4,186.1,7.0),.init(487.6,185.9,7.2)],
  [.init(11.8,11.1,7.2),.init(488.0,11.3,7.0),.init(11.8,187.0,7.2),.init(488.0,187.0,7.2)],
  [.init(13.7,14.4,9.4),.init(486.1,14.4,9.4),.init(14.2,184.0,9.2),.init(485.9,184.0,9.2)],
  [.init(15.2,16.5,9.1),.init(485.9,16.5,8.9),.init(15.0,184.6,8.7),.init(485.4,184.0,8.7)],
  [.init(12.0,10.9,7.2),.init(488.0,10.5,8.0),.init(12.2,187.4,7.2),.init(487.8,186.6,7.2)],
  [.init(12.0,10.9,7.2),.init(487.8,11.3,7.2),.init(12.0,185.9,7.2),.init(487.8,185.9,7.2)],
  [.init(12.2,11.8,7.2),.init(488.0,11.8,7.4),.init(12.0,186.8,7.2),.init(487.6,187.4,7.6)],
  [.init(14.6,15.5,7.2),.init(485.2,15.5,7.2),.init(14.1,181.8,7.8),.init(485.9,182.2,7.6)],
  [.init(10.7,10.7,6.7),.init(488.4,10.5,6.7),.init(10.5,187.4,6.7),.init(488.7,187.4,6.3)]
 ]
 /// Measured on the volume and transpose panels, 560 x 106.
 static let plates:[[Screw]]=[
  [.init(6.2,5.7,3.9),.init(553.6,5.8,3.9),.init(6.1,99.5,3.6),.init(553.7,99.0,3.9)],
  [.init(7.3,10.1,2.9),.init(552.8,10.1,3.0),.init(7.2,96.2,3.0),.init(552.8,96.2,3.0)],
  [.init(7.0,7.2,4.1),.init(552.9,6.8,3.8),.init(7.0,98.7,4.1),.init(553.0,98.6,4.1)],
  [.init(6.5,6.0,3.3),.init(553.3,6.0,3.2),.init(6.5,99.3,3.3),.init(553.3,99.3,3.3)],
  [.init(5.9,5.5,3.8),.init(554.1,5.4,3.8),.init(5.8,99.3,3.8),.init(554.2,99.0,3.7)],
  [.init(6.0,6.4,3.7),.init(553.7,6.4,3.7),.init(6.0,99.5,3.7),.init(553.7,99.6,3.7)],
  [.init(7.5,8.6,4.7),.init(552.3,8.6,4.7),.init(7.2,98.0,4.0),.init(552.0,98.0,4.0)],
  [.init(6.5,6.0,3.8),.init(553.3,6.1,3.8),.init(6.5,98.8,3.8),.init(553.3,98.7,3.9)],
  [.init(6.6,5.8,3.8),.init(553.6,6.0,3.8),.init(6.6,99.3,3.8),.init(553.6,99.3,3.8)],
  [.init(7.5,8.3,4.9),.init(552.4,7.8,5.1),.init(7.5,97.1,5.1),.init(552.4,97.2,5.1)],
  [.init(8.0,8.5,4.9),.init(552.8,8.2,4.9),.init(8.3,98.1,4.9),.init(552.8,98.1,4.9)],
  [.init(6.5,5.8,3.8),.init(553.5,5.6,3.8),.init(6.6,99.4,3.8),.init(553.6,99.6,3.8)],
  [.init(6.6,5.8,3.8),.init(553.6,5.9,3.7),.init(6.5,99.4,3.8),.init(553.7,99.3,3.8)],
  [.init(13.5,11.4,6.3),.init(545.8,11.5,6.2),.init(13.5,93.8,6.3),.init(545.8,93.8,6.2)],
  [.init(7.8,7.9,4.0),.init(551.8,7.9,4.0),.init(7.9,96.5,4.4),.init(551.7,96.3,4.1)],
  [.init(5.8,4.8,3.6),.init(553.8,5.0,3.4),.init(5.8,99.2,3.6),.init(553.7,99.2,3.7)]
 ]
 private static var heads=[String:Image]()
 /// Only the head, cut out of the picture of the panel.
 static func head(_ mixer:Bool,_ kind:Int,_ i:Int)->Image{
  let key="\(mixer)\(kind).\(i)";if let ready=heads[key]{return ready}
  let s=(mixer ? plates:faces)[kind][i],whole=mixer ? Stock.panel(kind):faceImage(kind),k=CGFloat(whole.width)/(mixer ? 560:500)
  let cut=whole.cropping(to:CGRect(x:(s.x-s.r)*k,y:(s.y-s.r)*k,width:2*s.r*k,height:2*s.r*k)) ?? whole
  let image=Image(decorative:cut,scale:2);heads[key]=image;return image
 }
 private static func faceImage(_ kind:Int)->CGImage{Hardware.face(kind)}
}
struct ScrewHead:View{
 let mixer:Bool,kind:Int,index:Int,r:CGFloat
 let out:Bool,hint:Bool
 @Environment(\.accessibilityReduceMotion) private var reduced
 var body:some View{
  let up:CGFloat=out ? 1:0,rise=max(4,r*1.05)
  ZStack{
   ZStack{ // the hole, and the thread that comes out of it
    Circle().fill(RadialGradient(colors:[.black,Color(hex:0x17130f)],center:.center,startRadius:0,endRadius:r)).frame(width:1.9*r,height:1.9*r)
    Canvas{ctx,size in
     let w=r*0.95,box=CGRect(x:size.width/2-w/2,y:size.height/2-rise,width:w,height:rise+r*0.78)
     ctx.fill(Path(box),with:.linearGradient(Gradient(colors:[Color(hex:0x4a443d),Color(hex:0xf0e9dd),Color(hex:0x6a6258)]),startPoint:CGPoint(x:box.minX,y:0),endPoint:CGPoint(x:box.maxX,y:0)))
     var lines=Path();var y=box.minY;while y<box.maxY{lines.move(to:CGPoint(x:box.minX,y:y+0.7));lines.addLine(to:CGPoint(x:box.maxX,y:y));y+=1.5}
     ctx.stroke(lines,with:.color(.black.opacity(0.65)),lineWidth:0.6)
    }.frame(width:4*r,height:4*r+2*rise)
   }.opacity(up)
   Screw.head(mixer,kind,index).resizable().interpolation(.high).frame(width:2*r,height:2*r).clipShape(Circle())
   .rotationEffect(.degrees(out ? (reduced ? -40:-430):hint ? -16:0))
   .scaleEffect(1+0.24*up)
   .shadow(color:.black.opacity(0.8*up),radius:2.2*up,x:1.2*up,y:2.6*up)
   .offset(y:-rise*up)
  }
  .animation(reduced ? .easeOut(duration:0.12):.timingCurve(0.3,0,0.25,1,duration:0.62),value:out)
  .animation(reduced ? nil:.spring(response:0.28,dampingFraction:0.6),value:hint)
  .allowsHitTesting(false)
 }
}
/// Knows where on the screen the panel is.
private struct Spot:NSViewRepresentable{
 final class Place{
  weak var view:NSView?
  /// The height left for a window above or below the panel, whichever is more.
  var room:CGFloat{
   guard let view,let window=view.window,let screen=window.screen ?? NSScreen.main else{return 500}
   let at=window.convertToScreen(view.convert(view.bounds,to:nil)),all=screen.visibleFrame
   return max(all.maxY-at.maxY,at.minY-all.minY)
  }
 }
 let place:Place
 func makeNSView(context:Context)->NSView{let v=NSView();place.view=v;return v}
 func updateNSView(_ v:NSView,context:Context){place.view=v}
}
private struct Screws<Choice:View>:ViewModifier{
 let mixer:Bool,kind:Int
 @ViewBuilder let choice:(CGFloat)->Choice
 @State private var out:Int?
 @State private var over:Int?
 @State private var open=false
 @State private var place=Spot.Place()
 @State private var room:CGFloat=500
 private var name:String{mixer ? "Choose a volume and transpose panel":"Choose a speed panel"}
 private func turn(_ i:Int){
  guard out==nil else{return}
  out=i
  DispatchQueue.main.asyncAfter(deadline:.now()+0.5){if out==i{room=place.room;open=true}}
 }
 func body(content:Content)->some View{
  content.background(Spot(place:place)).overlay{
   GeometryReader{box in
    let k=box.size.width/(mixer ? 560:500),all=(mixer ? Screw.plates:Screw.faces)[kind]
    ForEach(all.indices,id:\.self){i in
     let s=all[i],reach=max(22,2.6*s.r*k)
     ScrewHead(mixer:mixer,kind:kind,index:i,r:s.r*k,out:out==i,hint:over==i && out==nil).position(x:s.x*k,y:s.y*k)
     PointerSurface(cursor:.pointingHand){origin,pos,ended,_ in if ended,hypot(pos.x-origin.x,pos.y-origin.y)<6{turn(i)}}
     .frame(width:reach,height:reach)
     .onHover{on in if on{over=i}else if over==i{over=nil}}
     .help(name)
     .accessibilityElement().accessibilityLabel(name).accessibilityAddTraits(.isButton).accessibilityAction{turn(i)}.accessibilityHidden(i>0)
     .position(x:s.x*k,y:s.y*k)
    }
    let s=all[out ?? 0]
    // as high as the panel, so that the choice never covers the panel it changes
    Color.clear.frame(width:3*s.r*k,height:box.size.height).allowsHitTesting(false).popover(isPresented:$open){choice(room)}.position(x:s.x*k,y:box.size.height/2)
   }
  }
  .onChange(of:open){if !open{out=nil}}
 }
}
extension View{
 func screws<Choice:View>(mixer:Bool,_ kind:Int,@ViewBuilder choice:@escaping(CGFloat)->Choice)->some View{modifier(Screws(mixer:mixer,kind:kind,choice:choice))}
}
