import SwiftUI

/// The four screws of a board, as they are in its picture. A click on one turns it out a little and opens the choice of panels.
enum Screw{
 static let radius:CGFloat=4 // points
 /// They stand 4.6 mm from the sides and 30.4 mm from the middle: upper left, upper right, lower left, lower right.
 static func place(_ slot:Slot,_ i:Int)->CGPoint{
  let k=slot.width/slot.mm,x=4.6*k,y=30.4*k;return CGPoint(x:i%2==0 ? x:slot.width-x,y:Slot.height/2+(i<2 ? -y:y))
 }
 private static var heads=[String:Image]()
 /// Only the head, cut out of the picture of the board.
 static func head(_ slot:Slot,_ board:Board?,_ i:Int)->Image{
  guard let board else{return Image(systemName:"circle.fill")}
  let key="\(board.name).\(i)";if let ready=heads[key]{return ready}
  guard let cut=board.screw(slot,i) else{return Image(systemName:"circle.fill")}
  let image=Image(decorative:cut,scale:2);heads[key]=image;return image
 }
}
struct ScrewHead:View{
 let slot:Slot,board:Board?,index:Int,r:CGFloat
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
   Screw.head(slot,board,index).resizable().interpolation(.high).frame(width:2*r,height:2*r).clipShape(Circle())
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
struct Screws:ViewModifier{
 let slot:Slot,board:Board?
 @State private var out:Int?
 @State private var over:Int?
 private var name:String{"Choose a \(slot.name.lowercased()) panel"}
 private func turn(_ i:Int){
  guard out==nil else{return}
  out=i
  DispatchQueue.main.asyncAfter(deadline:.now()+0.3){if out==i{Desk.shared.show(.panel(slot));if !Desk.shared.open{out=nil}}}
 }
 func body(content:Content)->some View{
  content.overlay{
   ZStack(alignment:.topLeading){
    ForEach(0..<4,id:\.self){i in
     let at=Screw.place(slot,i),reach:CGFloat=17
     ScrewHead(slot:slot,board:board,index:i,r:Screw.radius,out:out==i,hint:over==i && out==nil).position(at)
     PointerSurface(cursor:.pointingHand){origin,pos,ended,_ in if ended,hypot(pos.x-origin.x,pos.y-origin.y)<6{turn(i)}}
     .frame(width:reach,height:reach)
     .onHover{on in if on{over=i}else if over==i{over=nil}}
     .help(name)
     .accessibilityElement().accessibilityLabel(name).accessibilityAddTraits(.isButton).accessibilityAction{turn(i)}.accessibilityHidden(i>0)
     .position(at)
    }
   }
  }
  // the panel that is being chosen has a screw out, also when one comes to it from the other panel
  .onReceive(Desk.shared.$topic.combineLatest(Desk.shared.$open)){topic,open in
   if open,topic == .panel(slot){if out==nil{out=0}}else if out != nil,open || topic != nil{out=nil}
  }
 }
}
