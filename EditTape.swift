import SwiftUI

/// The playhead. It comes in two where the song can be cut: `open` is 0 as always, 1 when the mouse is at it, 2 when a click cuts.
/// Nothing of it stands beyond `lo` and `hi`, the ends of the song.
struct Pin:Shape{
 var x:CGFloat,lo:CGFloat,hi:CGFloat
 var open:CGFloat
 var gap=false // what is between the halves instead of the halves
 var animatableData:CGFloat{get{open} set{open=newValue}}
 func path(in r:CGRect)->Path{
  let o=max(0,open),near=min(1,o),k=1+0.55*near,half=1.3*near+1.9*max(0,o-1),line=0.8+0.5*near
  func at(_ d:CGFloat,_ y:CGFloat)->CGPoint{CGPoint(x:min(hi,max(lo,x+d)),y:y)}
  var p=Path()
  if gap{
   if half>0{p.addLines([at(-half,0),at(half,0),at(half,r.height),at(-half,r.height)]);p.closeSubpath()}
   return p
  }
  let inner=half<0.5 ? 2*half-0.5:half // closed, they overlap: side by side a fine seam would show
  for s in [CGFloat(-1),1]{
   let half5=half+5*k,out=half+line
   let one=[at(s*inner,0),at(s*half5,0),at(s*half5,7*k),at(s*out,12*k-line),at(s*out,r.height),at(s*inner,r.height)]
   p.addLines(s>0 ? one:one.reversed());p.closeSubpath() // both the same way round, so that where they overlap is filled
  }
  return p
 }
}
/// The blade that takes the place of the mouse where the song can be cut. Its edge is on the cut, its point at the lower end.
private struct Blade:View{
 static let size=CGSize(width:13,height:50)
 private struct Steel:Shape{func path(in r:CGRect)->Path{var p=Path();p.addLines([CGPoint(x:0,y:r.maxY),CGPoint(x:0,y:4),CGPoint(x:r.maxX,y:0),CGPoint(x:r.maxX,y:r.maxY-12)]);p.closeSubpath();return p}}
 var body:some View{
  ZStack{
   Steel().fill(LinearGradient(colors:[Color(hex:0xfafcfd),Color(hex:0xb4bdc6),Color(hex:0xe3e8ec),Color(hex:0x8f99a3)],startPoint:.leading,endPoint:.trailing))
   Path{p in p.addLines([CGPoint(x:0,y:50),CGPoint(x:0,y:4),CGPoint(x:3.2,y:3),CGPoint(x:3.2,y:47)]);p.closeSubpath()}.fill(Color.white.opacity(0.85)) // ground thin
   Path{p in for y in [14.0,25,36]{p.move(to:CGPoint(x:3.2,y:y+3));p.addLine(to:CGPoint(x:13,y:y-6))}}.stroke(Color(hex:0x55606b).opacity(0.75),lineWidth:0.8) // where it can be snapped off
   Steel().stroke(Color.black.opacity(0.75),lineWidth:0.8)
  }.frame(width:Self.size.width,height:Self.size.height)
 }
}
/// The place of a cut just made: it opens from above, right behind the point of the blade, and closes again.
private struct Wound:View,Animatable{
 let x:CGFloat,arms:(CGFloat,CGFloat),tint:Color
 var fall:CGFloat,part:CGFloat
 var animatableData:AnimatablePair<CGFloat,CGFloat>{get{.init(fall,part)} set{fall=newValue.first;part=newValue.second}}
 var body:some View{
  Canvas{ctx,size in
   let h=size.height,tip=h*min(1,max(0,fall)),wide=7*part,low=wide*pow(max(0,min(1,(fall-0.55)/0.45)),2)
   guard tip>0 else{return}
   if wide>0.05{
    var gap=Path();gap.addLines([CGPoint(x:x-wide,y:0),CGPoint(x:x+wide,y:0),CGPoint(x:x+low,y:tip),CGPoint(x:x-low,y:tip)]);gap.closeSubpath();ctx.fill(gap,with:.color(Color(hex:0x05080c)))
   }
   var on=ctx;on.clip(to:Path(CGRect(x:0,y:0,width:size.width,height:tip)))
   for (side,arm) in [(CGFloat(-1),arms.0),(1,arms.1)]{
    let a=x+side*(max(0,wide)+0.5),b=x+side*(max(0,low)+0.5),tall=min(16,h*0.22)
    func block(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ high:CGFloat)->Path{Path(CGRect(x:side>0 ? x:x-w,y:y,width:w,height:high))}
    var line=Path();line.move(to:CGPoint(x:a,y:0));line.addLine(to:CGPoint(x:b,y:tip));on.stroke(line,with:.color(tint.opacity(0.7)),lineWidth:0.9)
    for p in [block(a,0,arm,3),block(a,0,min(3,arm),tall),block(b,h-3,arm,3),block(b,h-tall,min(3,arm),tall)]{on.fill(p,with:.color(tint))}
   }
  }.allowsHitTesting(false).accessibilityHidden(true)
 }
}
/// The waveform while a song is edited. It is always the whole file and never moves; what is cut away stays where it is, as a
/// grey clip. In the small window only the two ends can be moved; in full screen the song can be cut and pieces taken out.
struct EditTape:View{
 var start:Double,span:Double
 var expansion:CGFloat
 @ObservedObject var p:Player
 let ink:Color
 enum Grip:Equatable{case edge(Int,Int),roll(Int),slip(Int),blade,pin}
 @State private var grip:Grip?
 @State private var over:Grip?
 @State private var near:CGFloat? // where the mouse came to the pin; only then it offers to cut
 @State private var draft:Cuts?
 @State private var amount=0.0
 @State private var mouse=CGPoint.zero
 @State private var height:CGFloat=8 // of the mouse at the head of the pin, below the upper edge
 // a cut: the point of the blade, the opening behind it, and what of it has been shown to the end
 @State private var stroke:CGFloat=0
 @State private var fall:CGFloat=0
 @State private var part:CGFloat=0
 @State private var landed:UUID?
 @State private var shown:UUID?
 @State private var raised=false // the blade leaves the cut
 @State private var turn=0
 @Environment(\.accessibilityReduceMotion) private var reduceMotion
 static let tint=Color(hex:0xffd15c)
 private var full:Bool{p.fullEdit}

 /// Everything that depends on the size: where the pieces are.
 private struct Plan{
  let cuts:Cuts,whole:Double,w:CGFloat,begin:Double,d:Double,h:CGFloat,top:CGFloat
  func x(_ t:Double)->CGFloat{(t-begin)*w/d}          // a place on the tape
  func t(_ x:CGFloat)->Double{begin+x*d/w}
  var spans:[(CGFloat,CGFloat)]{cuts.pieces.map{(x($0.from),x($0.to))}}
  func head(_ t:Double)->CGFloat{x(min(whole,cuts.source(t)))}
  /// What is cut away: before the first piece, between the pieces, after the last.
  var gaps:[(CGFloat,CGFloat,Double)]{
   let p=cuts.pieces,starts=[0]+p.map(\.to),stops=p.map(\.from)+[whole]
   return zip(starts,stops).map{(x($0),x(max($0,$1)),$1-$0)}
  }
 }
 private func plan(_ size:CGSize)->Plan{
  let axis=max(0.00001,p.axis),top=p.crown(expansion),h=max(1,size.height-24*expansion-top)
  return Plan(cuts:draft ?? p.edit ?? .all,whole:p.editWhole,w:max(1,size.width),begin:start*axis,d:axis*span,h:h,top:top)
 }
 /// The seam that is just being cut: the piece at its left.
 private func seam(_ c:Cuts)->Int?{
  guard let s=p.slashed,s.id != shown,c.pieces.count>1 else{return nil}
  return (0..<c.pieces.count-1).first{abs(c.pieces[$0].to-s.at)<0.001 && abs(c.pieces[$0+1].from-s.at)<0.001}
 }
 private func armed(_ q:Plan)->Bool{grip.map{$0 == .blade} ?? (over == .blade && offers(q))}
 private func slash(){
  guard let id=p.slashed?.id else{return}
  if reduceMotion{shown=id;landed=id;turn+=1;return}
  stroke=0;fall=0;part=0;raised=false
  func after(_ t:Double,_ f:@escaping()->Void){DispatchQueue.main.asyncAfter(deadline:.now()+t){if p.slashed?.id==id{f()}}}
  after(0){withAnimation(.timingCurve(0.55,0,0.9,0.6,duration:0.16)){stroke=1;fall=1;part=1}}
  after(0.16){landed=id}
  after(0.24){withAnimation(.easeOut(duration:0.2)){raised=true};withAnimation(.easeOut(duration:0.26)){stroke=0.72};withAnimation(.spring(response:0.34,dampingFraction:0.62)){part=0}}
  after(0.72){shown=id;stroke=0;fall=0;part=0;raised=false;over=nil;turn+=1}
 }
 private func canSplit()->Bool{full && grip.map{$0 == .pin || $0 == .blade} != false && p.edit?.split(p.at) != nil}
 /// The mouse is at the pin: anywhere along the line, or about its head. While playing the pin leaves it behind.
 private func offers(_ q:Plan)->Bool{near.map{abs($0-q.head(p.at))<=14} == true && canSplit()}
 private func meets(_ pt:CGPoint,_ q:Plan)->Bool{
  let off=abs(pt.x-q.head(p.at));return canSplit() && (off<=6 || (off<=14 && pt.y<=q.top+27))
 }
 /// How far into a piece its edges can be taken hold of; the same width lights up.
 private static func reach(_ length:CGFloat)->CGFloat{min(10,max(4,length*0.3))}
 private func find(_ pt:CGPoint,_ q:Plan)->Grip{
  let head=q.head(p.at),s=q.spans,last=s.count-1,gaps=q.gaps
  if meets(pt,q),abs(pt.x-head)<=14,pt.y>=q.top,pt.y<=q.top+27{return .blade}
  if full{for i in 0..<last where abs(pt.x-(gaps[i+1].0+gaps[i+1].1)/2)<=11 && abs(pt.y-q.top-q.h/2)<=12{return .roll(i)}}
  if full,p.slipping,let i=s.firstIndex(where:{pt.x>=$0.0 && pt.x<$0.1}){return .slip(i)}
  var best:(CGFloat,Grip)?
  for (i,e) in s.enumerated(){
   let inner=Self.reach(e.1-e.0)
   for (side,off) in [(0,pt.x-e.0),(1,e.1-pt.x)]{
    let outermost=side==0 ? i==0:i==last
    let g=gaps[i+side]
    guard full || outermost,off>=(outermost ? -10:-min(8,(g.1-g.0)/3)),off<=inner else{continue}
    if best==nil || abs(off)<best!.0{best=(abs(off),.edge(i,side))}
   }
  }
  if let best{return best.1}
  if full,let i=(0..<last).first(where:{pt.x>gaps[$0+1].0 && pt.x<gaps[$0+1].1}){return .roll(i)}
  return .pin
 }
 /// A mark or the pin that is near enough attracts what is being moved.
 private func snapped(_ s:Double,_ q:Plan)->Double{
  let near=5*q.d/q.w
  return p.editMarks.map(\.time).filter{abs($0-s)<near}.min{abs($0-s)<abs($1-s)} ?? s
 }
 private func moment(_ x:CGFloat,_ q:Plan)->Double{
  min(p.duration,max(0,q.cuts.near(snapped(min(q.whole,max(0,q.t(x))),q))))
 }
 private func act(_ q:Plan,_ origin:CGPoint,_ pos:CGPoint,_ ended:Bool){
  guard let c=p.edit,p.duration>0,!p.editSaving else{grip=nil;return}
  if grip==nil{grip=find(origin,q);if p.isPlaying,grip != .pin,grip != .blade{p.toggle()}}
  let moved=abs(pos.x-origin.x)>2,by=(pos.x-origin.x)*q.d/q.w,whole=p.editWhole
  mouse=pos
  var new:Cuts?,side=0
  switch grip!{
  case .blade:if moved{grip = .pin}else if ended{p.splitEdit()}
  case .pin:break
  case .edge(let i,let s):
   side=s;let was=s==0 ? c.pieces[i].from:c.pieces[i].to
   let n=c.edge(i,s,snapped(was+by,q)-was,whole);new=n
   amount=(s==0 ? n.pieces[i].from:n.pieces[i].to)-was
  case .roll(let i):
   var d=by;let a=c.pieces[i].to+by,b=c.pieces[i+1].from+by
   if snapped(a,q) != a{d+=snapped(a,q)-a}else{d+=snapped(b,q)-b}
   let n=c.roll(i,d,whole);new=n;amount=n.pieces[i].to-c.pieces[i].to
  case .slip(let i):let n=c.slip(i,by,whole);new=n;amount=n.pieces[i].from-c.pieces[i].from
  }
  if grip == .pin{
   let t=moment(pos.x,q)
   if ended{if !moved || !p.isPlaying{pick(origin,q)};p.seek(t)}else{p.hold(t)}
  }
  guard let new else{if ended{done()};return}
  if !ended{draft=new;return}
  let g=grip!
  done()
  guard moved,new != c else{if !moved{pick(origin,q);p.seek(moment(origin.x,q))};return}
  switch g{
  case .edge(let i,_):
   if side==0{
    if i==0{p.change(new,pin:0)}else{p.change(new,listen:i)}
   }else if i==new.pieces.count-1{p.change(new,pin:max(0,new.total-2))}else{p.change(new,listen:i+1)}
  case .roll(let i):p.change(new,listen:i+1)
  case .slip(let i):p.editPick=i;p.change(new,listen:i)
  default:break
  }
 }
 private func pick(_ pt:CGPoint,_ q:Plan){
  guard full else{return}
  p.editPick=q.spans.firstIndex{pt.x>=$0.0 && pt.x<$0.1}
 }
 private func done(){grip=nil;draft=nil;amount=0;over=nil}

 var body:some View{
  GeometryReader{box in
   let q=plan(box.size),s=q.spans,active=grip ?? over
   ZStack(alignment:.topLeading){
    Canvas{ctx,size in draw(ctx,size,q,active)}
    .background(Color.black.opacity(0.36)).frame(width:q.w,height:q.h).part("plot").offset(y:q.top)
    PointerSurface(scaling:{factor,fraction in p.scale(factor,fraction)},panning:{p.pan($0)},gutter:Wave.gutter,shapes:{pt in
     guard !p.editSaving else{return nil}
     switch find(pt,q){
     case .edge(_,let side):return .brackets[side]
     case .roll:return .resizeLeftRight
     case .slip:return NSEvent.pressedMouseButtons==0 ? .openHand:.closedHand
     case .blade:return .unseen // the blade is drawn
     case .pin:return .arrow
     }
    },turn:turn){origin,pos,ended,_ in act(q,origin,pos,ended)}
    .frame(width:q.w+2*Wave.gutter,height:q.h+q.top)
    .onContinuousHover{phase in // before the offset, or it would be told places 8 points too far left
     switch phase{
     case .active(let pt):
      let at=CGPoint(x:pt.x-Wave.gutter,y:pt.y),g=find(at,q),n=meets(at,q) ? at.x:nil
      if g == .blade,height != at.y-q.top{height=at.y-q.top}
      if over != g{over=g};if near != n{near=n}
     case .ended:over=nil;near=nil
     }
    }
    .offset(x:-Wave.gutter)
    .help(help(active))
    Group{
     if let i=seam(q.cuts){Wound(x:s[i].1,arms:(Self.arm(s[i]),Self.arm(s[i+1])),tint:Self.tint,fall:fall,part:part).frame(width:q.w,height:q.h).offset(y:q.top)}
     pin(q,active).opacity(seam(q.cuts) != nil && !raised ? 0:1) // it makes way for the cut
     if full{
      ForEach(0..<max(0,s.count-1),id:\.self){i in
       let hot=active == .roll(i)
       let g=q.gaps[i+1],x=(g.0+g.1)/2
       if x > -12,x<q.w+12,seam(q.cuts) != i{
        Image(systemName:"arrow.left.and.right").font(.system(size:13,weight:.bold)).foregroundStyle(hot ? .white:Color(white:0.66))
        .shadow(color:.black,radius:1).shadow(color:.black.opacity(0.9),radius:2.5)
        .position(x:x,y:q.top+q.h/2)
       }
      }
     }
     if draft != nil{
      Text(String(format:"%+.2f s",amount)).font(.system(size:11,weight:.semibold,design:.monospaced)).foregroundStyle(Self.tint)
      .padding(.horizontal,7).padding(.vertical,4).background(.black.opacity(0.9),in:RoundedRectangle(cornerRadius:4))
      .position(x:min(q.w-40,max(40,mouse.x)),y:q.top+q.h-14)
     }
    }.allowsHitTesting(false).accessibilityHidden(true)
    if !p.editMarks.isEmpty{
     TapeLayer(player:p,marks:p.editMarks,width:q.w,top:q.top,bottom:q.top+q.h,begin:q.begin,span:q.d,cuts:q.cuts).disabled(p.editSaving)
    }
    if expansion>0.5{hidden(q);chosen(q)}
    bar.frame(width:q.w,alignment:.trailing).offset(x:expansion>0.5 ? 0:-4,y:expansion>0.5 ? q.top+q.h+1:q.top+q.h-27)
   }.frame(width:q.w,height:box.size.height,alignment:.topLeading).clipShape(Wave.Gutters(width:Wave.gutter))
   .overlay(alignment:.topLeading){blade(q)}
   .onChange(of:armed(q)){turn+=1}
   .onChange(of:p.slashed){slash()}
  }
  .accessibilityElement(children:.contain).accessibilityLabel("Editing the song")
 }
 private static func arm(_ e:(CGFloat,CGFloat))->CGFloat{min(14,max(4,(e.1-e.0)*0.35))}
 /// It is lifted off the tape where a click cuts, comes down with the click, and is taken away.
 private func blade(_ q:Plan)->some View{
  let cutting=seam(q.cuts) != nil,on=armed(q) || (cutting && !raised),x=cutting ? q.x(p.slashed!.at):q.head(p.at),rest=grip == .blade ? height+3:height
  return Blade()
   .shadow(color:.black.opacity(on ? 0.55:0.9),radius:on ? 5:1,x:on ? 5:1,y:on ? 5:1)
   .rotationEffect(.degrees(on || reduceMotion ? 0:cutting ? 7:48),anchor:.bottomLeading)
   .scaleEffect(on || reduceMotion ? 1:0.86,anchor:.bottomLeading)
   .offset(y:on || cutting || reduceMotion ? 0:9)
   .opacity(on ? 1:0)
   .animation(.spring(response:reduceMotion ? 0.1:0.3,dampingFraction:reduceMotion ? 1:0.66),value:on)
   .offset(x:x,y:q.top+rest+(q.h-rest)*stroke-Blade.size.height)
   .allowsHitTesting(false).accessibilityHidden(true)
 }
 /// Always there while it only opens: a view that comes and goes under the mouse ends its hovering.
 @ViewBuilder private func pin(_ q:Plan,_ active:Grip?)->some View{
  let head=q.head(p.at),s=q.spans
  if draft==nil,head >= -0.1,head<=q.w+0.1,let first=s.first,let last=s.last{
   let lo=max(0,first.0),hi=min(q.w,max(lo+1.6,last.1)),x=min(hi-0.8,max(lo+0.8,head)),open:CGFloat=offers(q) ? (active == .blade ? 2:1):0
   ZStack{
    Pin(x:x,lo:lo,hi:hi,open:open,gap:true).fill(Color(hex:0x0a0f17).opacity(0.85))
    Pin(x:x,lo:lo,hi:hi,open:open).fill(.white).shadow(color:.black.opacity(open>0 ? 0.8:0),radius:1.5)
   }.frame(width:q.w,height:q.h).offset(y:q.top)
   .animation(reduceMotion ? nil:.spring(response:0.24,dampingFraction:0.74),value:open)
  }
 }
 /// How much is cut away, under each grey clip.
 private func hidden(_ q:Plan)->some View{
  let seen=q.gaps.filter{$0.2>=0.05 && $0.1>0 && $0.0<q.w}.map{((max(0,$0.0)+min(q.w,$0.1))/2,$0.2)}
  var kept=[(CGFloat,Double)](),edge:CGFloat = -100
  let basket=basketPlace(q)
  for o in seen{let x=max(24,o.0);if x-edge>=54,x<q.w-190,basket.map{abs($0-x)>=44} != false{kept.append((x,o.1));edge=x}} // the buttons are at the right
  return ForEach(Array(kept.enumerated()),id:\.offset){_,o in
   Text(String(format:"−%.1f s",o.1)).font(.system(size:10,weight:.medium,design:.monospaced)).foregroundStyle(ivory.opacity(0.7)).fixedSize()
   .position(x:o.0,y:q.top+q.h+12)
  }.allowsHitTesting(false)
 }
 private func basketPlace(_ q:Plan)->CGFloat?{
  guard full,draft==nil,q.cuts.pieces.count>1,let i=p.editPick,q.cuts.pieces.indices.contains(i) else{return nil}
  let (a,b)=q.spans[i];guard b>0,a<q.w else{return nil}
  return min(q.w-206,max(16,(max(0,a)+min(q.w,b))/2))
 }
 /// Under the chosen piece, as under a loop: how far it goes, and the waste basket that takes it out.
 @ViewBuilder private func chosen(_ q:Plan)->some View{
  if let x=basketPlace(q),let i=p.editPick{
   let (a,b)=q.spans[i],l=max(0,a)+30,r=min(q.w-180,b-30)
   ZStack(alignment:.topLeading){
    Path{t in
     if x-14>l{t.move(to:CGPoint(x:l,y:12));t.addLine(to:CGPoint(x:x-14,y:12))}
     if r>x+14{t.move(to:CGPoint(x:x+14,y:12));t.addLine(to:CGPoint(x:r,y:12))}
    }.stroke(Self.tint.opacity(0.75),style:StrokeStyle(lineWidth:1.2,dash:[4,3])).allowsHitTesting(false)
    CaptionKey(symbol:"trash.fill",ink:Self.tint,label:"Take this piece out"){p.deletePiece()}.help("Take this piece out  (Delete)").position(x:x,y:10)
   }.frame(width:q.w,height:24).offset(y:q.top+q.h)
  }
 }
 private var bar:some View{
  HStack(spacing:9){
   if p.editSaving{ProgressView().controlSize(.small);Text("Writing the file…").foregroundStyle(ivory)
    Button("Cancel"){Edit.stop()}.foregroundStyle(ivory).help("Stop writing; the song stays as it was")}
   else{
    if expansion>0.5{
     Text(clock((draft ?? p.edit)?.total ?? 0)).monospacedDigit().foregroundStyle(Self.tint).fixedSize().help("How long the song will be")
    }
    if expansion<=0.5{ // in full screen there is a key for it
     Button{p.addMark()}label:{Image(systemName:"bookmark").frame(width:18,height:18).contentShape(Rectangle())}.foregroundStyle(ivory).help("Mark this place  (B)").accessibilityLabel("Mark this place")
    }
    Button{p.undoEdit()}label:{Image(systemName:"arrow.uturn.backward").frame(width:18,height:18).contentShape(Rectangle())}
    .foregroundStyle(ivory.opacity(p.editPast.isEmpty ? 0.3:1)).disabled(p.editPast.isEmpty).help("Undo  (⌘Z)").accessibilityLabel("Undo")
    Button("Cancel"){p.cancelEdit()}.foregroundStyle(ivory).help("Leave the song as it was  (Esc)")
    Button{p.askEdit()}label:{Text("Done").foregroundStyle(.black.opacity(0.85)).padding(.horizontal,11).frame(height:18).background(Self.tint,in:RoundedRectangle(cornerRadius:4)).contentShape(Rectangle())}
   }
  }.buttonStyle(.plain).font(.system(size:11,weight:.semibold)).padding(.horizontal,8).frame(height:24)
  .background(.black.opacity(0.86),in:RoundedRectangle(cornerRadius:6)).fixedSize()
 }
 private func clock(_ t:Double)->String{let v=Int((t*10).rounded());return String(format:"%d:%02d.%d",v/600,(v/10)%60,v%10)}
 private func help(_ g:Grip?)->String{
  switch g{
  case .edge(_,let side):return side==0 ? "Drag to change where this begins":"Drag to change where this ends"
  case .roll:return "Drag to move the cut: one piece gets longer, the other shorter"
  case .slip:return "Drag to move the piece along the song"
  case .blade:return "Cut here  (S)"
  default:return full ? "Click to move the playhead and choose a piece · Hold T and drag to move a piece along the song":"Drag the edges to where the song should begin and end"
  }
 }
 /// What is cut away: a piece of blank material in the place of the sound.
 private func slug(_ ctx:GraphicsContext,_ r:CGRect){
  ctx.fill(Path(r),with:.color(Color(hex:0x4b4f53)))
  ctx.fill(Path(CGRect(x:r.minX,y:0,width:r.width,height:1)),with:.color(.white.opacity(0.16)))
  ctx.fill(Path(CGRect(x:r.minX,y:r.maxY-1.2,width:r.width,height:1.2)),with:.color(.black.opacity(0.4)))
 }
 private func draw(_ ctx:GraphicsContext,_ size:CGSize,_ q:Plan,_ active:Grip?){
  let w=q.w,h=size.height,mid=h/2,s=q.spans,pieces=q.cuts.pieces,whole=p.editWhole
  guard !pieces.isEmpty,whole>0 else{return}
  let fresh=seam(q.cuts),pick=fresh != nil && landed != p.slashed?.id ? nil:p.editPick // chosen when the blade is through
  var grid=Path()
  for i in 1..<4{let y=h*Double(i)/4;grid.move(to:CGPoint(x:0,y:y));grid.addLine(to:CGPoint(x:w,y:y))}
  ctx.stroke(grid,with:.color(ink.opacity(0.11)),lineWidth:0.6)
  for (i,e) in s.enumerated() where e.1>0 && e.0<w{
   let on=full && pick==i,box=Path(CGRect(x:e.0,y:0,width:max(0,e.1-e.0),height:h))
   ctx.fill(box,with:.color(on ? Self.tint.opacity(0.15):ink.opacity(0.055)))
  }
  for g in q.gaps where g.1-g.0>0.3 && g.1>0 && g.0<w{slug(ctx,CGRect(x:g.0,y:0,width:g.1-g.0,height:h))}
  // the sound: what is played, what is chosen, what is cut away
  let bars=Int(w*1.5),n=p.peaks.count,head=q.head(p.at)
  var played=Path(),rest=Path(),chosen=Path()
  if n>0{
   for k in 0..<bars{
    let x=Double(k)*w/Double(bars),at=q.t(x),wide=q.d/Double(bars),i=pieces.firstIndex{at>=$0.from && at<$0.to}
    guard at>=0,at<whole else{continue}
    let a=min(n-1,Int(at/whole*Double(n))),b=min(n,max(a+1,Int((at+wide)/whole*Double(n))))
    let height=max(0.6,Double(p.peaks[a..<b].max() ?? 0)*(mid-7)),bar=CGRect(x:x,y:mid-height,width:0.57,height:height*2)
    if i==nil{continue}else if full,pick==i{chosen.addRect(bar)}else if x<head{played.addRect(bar)}else{rest.addRect(bar)}
   }
   ctx.fill(rest,with:.color(ink.opacity(0.6)));ctx.fill(played,with:.color(ink));ctx.fill(chosen,with:.color(Self.tint))
  }
  // [ and ]
  for (i,e) in s.enumerated(){
   for (side,x) in [(0,e.0),(1,e.1)]{
    let outermost=side==0 ? i==0:i==s.count-1
    guard x>=(-1),x<=w+1,fresh.map{($0==i && side==1) || ($0+1==i && side==0)} != true else{continue}
    if !full && !outermost{if side==1{ctx.fill(Path(CGRect(x:x-0.5,y:0,width:1,height:h)),with:.color(ink.opacity(0.5)))};continue}
    var hot=active == .edge(i,side)
    if case .roll(let j)=active{hot=(i==j && side==1) || (i==j+1 && side==0)}
    if case .slip(let j)=active{hot=i==j}
    // corners, and a fine line that is exactly the edge; between two pieces that touch a hairline shows the cut
    let into:CGFloat=side==0 ? 1:-1,out=x+into*(outermost ? 0:0.5),arm=Self.arm(e),tall=min(16,h*0.22),color=hot ? Color.white:Self.tint
    func bar(_ y:CGFloat,_ wide:CGFloat,_ high:CGFloat)->Path{Path(CGRect(x:into>0 ? out:out-wide,y:y,width:wide,height:high))}
    if hot{ctx.fill(bar(0,Self.reach(e.1-e.0),h),with:.color(.white.opacity(0.34)))}
    ctx.fill(bar(0,hot ? 1.6:0.8,h),with:.color(color.opacity(hot ? 1:0.55)))
    var corners=Path();for y in [0,h-3]{corners.addPath(bar(y,arm,3))};for y in [0,h-tall]{corners.addPath(bar(y,min(3,arm),tall))}
    ctx.fill(corners,with:.color(color))
   }
  }
 }
}
