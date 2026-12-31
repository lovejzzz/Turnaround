import SwiftUI

/// The playhead. It comes in two where the song can be cut: `open` is 0 as always, 1 when the mouse is at its line.
/// Nothing of it stands beyond `lo` and `hi`, the ends of the song.
struct Pin:Shape{
 var x:CGFloat,lo:CGFloat,hi:CGFloat
 var open:CGFloat
 var gap=false // what is between the halves instead of the halves
 var blade:CGFloat=0 // more than 0: the head is being a blade, which is drawn above everything else
 var animatableData:AnimatablePair<CGFloat,CGFloat>{get{.init(open,blade)} set{open=newValue.first;blade=newValue.second}}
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
   let one=blade>0.001 ? [at(s*inner,0),at(s*out,0),at(s*out,r.height),at(s*inner,r.height)]
    :[at(s*inner,0),at(s*half5,0),at(s*half5,7*k),at(s*out,12*k-line),at(s*out,r.height),at(s*inner,r.height)]
   p.addLines(s>0 ? one:one.reversed());p.closeSubpath() // both the same way round, so that where they overlap is filled
  }
  return p
 }
}
/// The head of the playhead as it turns into a blade, flat like the playhead itself: 0 is the head, 1 the blade.
/// Its right half grows into the blade while its left half draws in. `x` 0 is the cut and `y` 0 the upper edge of the tape;
/// the slanted end is ground, a white edge on a grey blade.
private struct Knife:View,Animatable{
 static let room=CGSize(width:16,height:22),tip:CGFloat=18 // what it needs beside and above that place; how far it reaches down
 var turned:CGFloat,open:CGFloat // open: as in the Pin, whose head it takes over just as it is
 var animatableData:AnimatablePair<CGFloat,CGFloat>{get{.init(turned,open)} set{turned=newValue.first;open=newValue.second}}
 private static func smooth(_ t:CGFloat)->CGFloat{let t=min(1,max(0,t));return t*t*t*(t*(t*6-15)+10)}
 var body:some View{
  Canvas{ctx,_ in
   guard turned>0.001 else{return}
   ctx.translateBy(x:Self.room.width,y:Self.room.height)
   func mix(_ a:CGFloat,_ b:CGFloat,_ m:CGFloat)->CGFloat{a+(b-a)*m}
   func shape(_ p:[(CGFloat,CGFloat)])->Path{var o=Path();o.addLines(p.map{CGPoint(x:$0.0,y:$0.1)});o.closeSubpath();return o}
   let near=min(1,max(0,open)),k=1+0.55*near,half=1.3*near,line=0.8+0.5*near,inner=half-0.8*(1-near)
   let c=Self.smooth(turned*1.5),e=Self.smooth((turned-0.12)/0.88)
   let left = mix(-(half+5*k),-0.8,c)
   let small=shape([(left,0),(min(0,-inner),0),(min(0,-inner),12*k-line),(max(left,-(half+line)),12*k-line),(left,mix(7*k,12*k-line,c))])
   let top=mix(0,-14,e),right=mix(half+5*k,13,e),side=mix(7*k,4.2,e),tip=mix(12*k-line,Self.tip,e),back=mix(inner,-0.8,e)
   let big=shape([(back,top),(right,top),(right,side),(mix(half+line,0.2,e),tip),(back,tip)])
   var soft=ctx;soft.addFilter(.shadow(color:.black.opacity(0.7*max(near,e)),radius:1.5))
   soft.drawLayer{l in l.fill(small,with:.color(.white));l.fill(big,with:.color(.white))}
   let ground=mix(0,6,e) // how much of the end is ground
   ctx.clip(to:big)
   ctx.fill(shape([(back,top),(right,top),(right,side-ground),(back,tip-ground+0.3)]),with:.color(Color(hex:0xaeb7bf).opacity(e)))
   var edge=Path();edge.move(to:CGPoint(x:back,y:tip-ground+0.3));edge.addLine(to:CGPoint(x:right,y:side-ground))
   ctx.stroke(edge,with:.color(Color(hex:0x39424a).opacity(min(1,max(0,(e-0.3)/0.6)))),lineWidth:1)
  }.frame(width:2*Self.room.width,height:Self.room.height+Self.tip+6).allowsHitTesting(false).accessibilityHidden(true)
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
/// The waveform while a song is edited. It is the whole file; what is cut away stays where it is, as a grey clip,
/// until that is chosen and deleted as well. In the small window only the two ends can be moved; in full screen the song can be cut and pieces taken out.
struct EditTape:View{
 @Environment(\.caseID) private var skin
 private var ivory:Color{CaseStyle(skin).text}
 var start:Double,span:Double
 var expansion:CGFloat
 @ObservedObject var p:Player
 let ink:Color
 enum Grip:Equatable{case edge(Int,Int),slip(Int),blade,pin}
 @State private var grip:Grip?
 @State private var over:Grip?
 @State private var near:CGFloat? // where the mouse came to the pin; only then it offers to cut
 @State private var draft:Cuts?
 private final class Spot{var x:CGFloat?} // where the mouse is; kept without drawing anything anew
 @State private var spot=Spot()
 @State private var aim:CGFloat? // the same while the mouse is a blade
 @State private var amount=0.0
 @State private var mouse=CGPoint.zero
 // a cut: the point of the blade, the opening behind it, and what of it has been shown to the end
 @State private var stroke:CGFloat=0
 @State private var fall:CGFloat=0
 @State private var part:CGFloat=0
 @State private var landed:UUID?
 @State private var shown:UUID?
 @State private var raised=false // the blade is through and goes back up
 @State private var turn=0
 @Environment(\.accessibilityReduceMotion) private var reduceMotion
 static let tint=Color(hex:0xffd15c)
 private var full:Bool{p.fullEdit}

 /// Everything that depends on the size: where the pieces are.
 private struct Plan{
  let cuts:Cuts,whole:Double,w:CGFloat,begin:Double,d:Double,h:CGFloat,top:CGFloat
  func x(_ t:Double)->CGFloat{(cuts.tape(t)-begin)*w/d} // where a moment of the file is
  func t(_ x:CGFloat)->Double{cuts.file(begin+x*d/w)}
  var spans:[(CGFloat,CGFloat)]{cuts.pieces.map{(x($0.from),x($0.to))}}
  func head(_ t:Double)->CGFloat{(t-begin)*w/d} // where a moment of the tape is
  /// What is cut away: before the first piece, between the pieces, after the last.
  var gaps:[(CGFloat,CGFloat,Double)]{
   let p=cuts.pieces,starts=[0]+p.map(\.to),stops=p.map(\.from)+[whole]
   return zip(starts,stops).map{(x($0),x(max($0,$1)),cuts.tape($1)-cuts.tape($0))}
  }
 }
 private func plan(_ size:CGSize)->Plan{
  let axis=max(0.00001,p.axis),top=p.crown(expansion),h=max(1,size.height-Wave.foot*expansion-top)
  return Plan(cuts:draft ?? p.edit ?? .all,whole:p.editWhole,w:max(1,size.width),begin:start*axis,d:axis*span,h:h,top:top)
 }
 /// The seam that is just being cut: the piece at its left.
 private func seam(_ c:Cuts)->Int?{
  guard let s=p.slashed,s.id != shown,c.pieces.count>1 else{return nil}
  return (0..<c.pieces.count-1).first{abs(c.pieces[$0].to-s.at)<0.001 && abs(c.pieces[$0+1].from-s.at)<0.001}
 }
 /// B: the mouse itself is the blade, with a line through the tape.
 private var blading:Bool{full && p.blading}
 private func armed(_ q:Plan)->Bool{!blading && (grip.map{$0 == .blade} ?? (over == .blade && offers(q)))}
 private func slash(){
  guard let id=p.slashed?.id else{return}
  if reduceMotion{shown=id;landed=id;turn+=1;return}
  stroke=0;fall=0;part=0;raised=false
  func after(_ t:Double,_ f:@escaping()->Void){DispatchQueue.main.asyncAfter(deadline:.now()+t){if p.slashed?.id==id{f()}}}
  after(0){withAnimation(.timingCurve(0.55,0,0.9,0.6,duration:0.16)){stroke=1;fall=1;part=1}}
  after(0.16){landed=id}
  after(0.24){raised=true;withAnimation(.easeInOut(duration:0.24)){stroke=0};withAnimation(.spring(response:0.34,dampingFraction:0.62)){part=0}}
  after(0.72){shown=id;stroke=0;fall=0;part=0;raised=false;over=nil;turn+=1}
 }
 private func canSplit()->Bool{full && grip.map{$0 == .pin || $0 == .blade} != false && p.canCut}
 /// The mouse is at the pin: anywhere along the line, or about its head. While playing the pin leaves it behind.
 private func offers(_ q:Plan)->Bool{!blading && near.map{abs($0-q.head(p.at))<=14} == true && canSplit()}
 private func meets(_ pt:CGPoint,_ q:Plan)->Bool{
  let off=abs(pt.x-q.head(p.at));return canSplit() && (off<=6 || (off<=14 && pt.y<=q.top+27))
 }
 /// How far into a piece its edges can be taken hold of; the same width lights up.
 private static func reach(_ length:CGFloat)->CGFloat{min(18,max(5,length*0.35))}
 private func find(_ pt:CGPoint,_ q:Plan)->Grip{
  if blading{return .blade}
  let head=q.head(p.at),s=q.spans,last=s.count-1,gaps=q.gaps
  if meets(pt,q),abs(pt.x-head)<=14,pt.y>=q.top,pt.y<=q.top+27{return .blade}
  if full,p.slipping,let i=s.firstIndex(where:{pt.x>=$0.0 && pt.x<$0.1}){return .slip(i)}
  var best:(CGFloat,Grip)?
  for (i,e) in s.enumerated(){
   let inner=Self.reach(e.1-e.0)
   for (side,off) in [(0,pt.x-e.0),(1,e.1-pt.x)]{
    let outermost=side==0 ? i==0:i==last
    let g=gaps[i+side]
    guard full || outermost,off>=(outermost ? -14:-min(14,(g.1-g.0)/3)),off<=inner else{continue}
    if best==nil || abs(off)<best!.0{best=(abs(off),.edge(i,side))}
   }
  }
  if let best{return best.1}
  return .pin
 }
 /// A mark or the pin that is near enough attracts what is being moved.
 private func snapped(_ s:Double,_ q:Plan)->Double{
  let near=5*q.d/q.w
  return p.editMarks.map(\.time).filter{abs($0-s)<near}.min{abs($0-s)<abs($1-s)} ?? s
 }
 /// Where the blade cuts, as a moment of the file: a mark or the pin attracts it.
 private func target(_ x:CGFloat,_ q:Plan)->Double{
  let near=5*q.d/q.w,s=min(q.whole,max(0,q.t(x))),pin=q.cuts.file(p.at)
  return (p.editMarks.map(\.time)+[pin]).filter{abs($0-s)<near}.min{abs($0-s)<abs($1-s)} ?? s
 }
 private func moment(_ x:CGFloat,_ q:Plan)->Double{
  min(p.duration,max(0,q.cuts.tape(snapped(min(q.whole,max(0,q.t(x))),q))))
 }
 private func act(_ q:Plan,_ origin:CGPoint,_ pos:CGPoint,_ ended:Bool){
  guard let c=p.edit,p.duration>0,!p.editSaving else{grip=nil;return}
  if blading,grip==nil || grip == .blade{
   aim=pos.x;grip=ended ? nil:.blade
   if ended,pos.x>=0,pos.x<=q.w{p.splitEdit(at:target(pos.x,q))}
   return
  }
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
    let s=new.pieces[i].from;if i==0{p.change(new,pin:new.tape(s))}else{p.change(new,listen:s)}
   }else{let s=new.pieces[i].to;if i==new.pieces.count-1{p.change(new,pin:max(0,new.tape(s)-2))}else{p.change(new,listen:s)}}
  case .slip(let i):p.editPick=i;p.change(new,listen:new.pieces[i].from)
  default:break
  }
 }
 private func pick(_ pt:CGPoint,_ q:Plan){
  guard full else{return}
  p.editPick=q.spans.firstIndex{pt.x>=$0.0 && pt.x<$0.1}
  p.editGap=p.editPick==nil ? q.gaps.firstIndex{$0.1-$0.0>0.3 && pt.x>=$0.0 && pt.x<=$0.1}:nil
 }
 private func done(){grip=nil;draft=nil;amount=0;over=nil}

 var body:some View{
  GeometryReader{box in
   let q=plan(box.size),s=q.spans,active=grip ?? over
   ZStack(alignment:.topLeading){
    // what stands still is drawn once; while the song plays only the border between played and to come goes on
    ZStack{
     Canvas{ctx,size in ground(ctx,size,q)}
     Canvas{ctx,size in sound(ctx,size,q,ink.opacity(0.6))}.modifier(TapePast(head:p.head,place:place(q),past:false))
     Canvas{ctx,size in sound(ctx,size,q,ink)}.modifier(TapePast(head:p.head,place:place(q),past:true))
     Canvas{ctx,size in marks(ctx,size,q,active)}
    }
    .background(Color.black.opacity(0.36)).frame(width:q.w,height:q.h).part("plot").offset(y:q.top)
    PointerSurface(scaling:{factor,fraction in p.scale(factor,fraction)},panning:{p.pan($0)},gutter:Wave.gutter,shapes:{pt in
     guard !p.editSaving else{return nil}
     switch find(pt,q){
     case .edge(_,let side):return .brackets[side]
     case .slip:return NSEvent.pressedMouseButtons==0 ? .openHand:.closedHand
     case .blade:return .unseen // the playhead is the blade
     case .pin:return .arrow
     }
    },turn:turn){origin,pos,ended,_ in act(q,origin,pos,ended)}
    .frame(width:q.w+2*Wave.gutter,height:q.h+q.top)
    .onContinuousHover{phase in // before the offset, or it would be told places 8 points too far left
     switch phase{
     case .active(let pt):
      let at=CGPoint(x:pt.x-Wave.gutter,y:pt.y)
      spot.x=at.x;if blading,aim != at.x{aim=at.x}
      let g=find(at,q),n=meets(at,q) ? at.x:nil
      if over != g{over=g};if near != n{near=n}
     case .ended:over=nil;near=nil;spot.x=nil;if aim != nil{aim=nil}
     }
    }
    .offset(x:-Wave.gutter)
    .help(help(active))
    Group{
     if let i=seam(q.cuts){Wound(x:s[i].1,arms:(Self.arm(s[i]),Self.arm(s[i+1])),tint:Self.tint,fall:fall,part:part).frame(width:q.w,height:q.h).offset(y:q.top)}
     Color.clear.frame(width:q.w,height:q.h).overlay(alignment:.topLeading){Following(head:p.head){pin(q,active)}}.opacity(seam(q.cuts) != nil && !raised && !blading ? 0:1) // its line makes way for the cut
     if draft != nil{
      Text(String(format:"%+.2f s",amount)).font(.system(size:11,weight:.semibold,design:.monospaced)).foregroundStyle(Self.tint)
      .padding(.horizontal,7).padding(.vertical,4).background(.black.opacity(0.9),in:RoundedRectangle(cornerRadius:4))
      .position(x:min(q.w-40,max(40,mouse.x)),y:q.top+q.h-14)
     }
    }.allowsHitTesting(false).accessibilityHidden(true)
    if !p.editMarks.isEmpty{
     TapeLayer(player:p,marks:p.editMarks,width:q.w,top:q.top,bottom:q.top+q.h,begin:q.begin,span:q.d,cuts:q.cuts,aside:expansion>0.5 ? 64:0).disabled(p.editSaving)
    }
    if expansion>0.5{
     hidden(q);chosen(q)
     Text(p.edit==nil ? "":clock(q.cuts.total)).font(.system(size:13,weight:.semibold,design:.monospaced)).foregroundStyle(Self.tint).fixedSize()
     .frame(width:q.w,alignment:.trailing).offset(y:q.top-20).help("How long the song will be").allowsHitTesting(false)
    }
    if expansion<0.5{bar.opacity(Double(1-2*expansion)).frame(width:q.w,alignment:.trailing).offset(x:-4,y:q.top+q.h-27)}
   }.frame(width:q.w,height:box.size.height,alignment:.topLeading).clipShape(Wave.Gutters(width:Wave.gutter))
   .overlay(alignment:.topLeading){Following(head:p.head){blade(q).onChange(of:armed(q)){turn+=1}}}
   .onChange(of:p.slashed){slash()}
   .onChange(of:blading){aim=blading ? spot.x:nil;grip=nil;turn+=1}
  }
  .accessibilityElement(children:.contain).accessibilityLabel("Editing the song")
 }
 private static func arm(_ e:(CGFloat,CGFloat))->CGFloat{min(14,max(4,(e.1-e.0)*0.35))}
 /// The head of the playhead turns into a blade where a click cuts, comes down with the click, goes back up and is the head again.
 private func turned(_ q:Plan)->Bool{!blading && turnedNow(q)}
 private func turnedNow(_ q:Plan)->Bool{draft==nil && (armed(q) || (seam(q.cuts) != nil && !raised))}
 private var turning:Animation?{reduceMotion ? nil:.linear(duration:0.34)} // the curves are in the Knife
 private func blade(_ q:Plan)->some View{
  let cutting=seam(q.cuts) != nil,down=cutting && !raised
  let free=aim.flatMap{$0>=0 && $0<=q.w ? target($0,q):nil},x=blading ? (down ? q.x(p.slashed!.at):free.map(q.x) ?? 0):cutting ? q.x(p.slashed!.at):q.head(p.at)
  let on=blading ? free != nil || down:turned(q),able = !blading || cutting || free.map{q.cuts.split($0) != nil} == true
  return ZStack(alignment:.topLeading){
   if blading,on,!down{Rectangle().fill(.white).frame(width:1.6,height:q.h).shadow(color:.black.opacity(0.8),radius:1.5).offset(x:x-0.8,y:q.top)}
   Knife(turned:on ? 1:0,open:!on && offers(q) ? 1:0).animation(turning,value:on)
    .offset(x:x-Knife.room.width,y:q.top-Knife.room.height+max(0,q.h-Knife.tip)*stroke)
  }.opacity(able ? 1:0.4).allowsHitTesting(false).accessibilityHidden(true)
 }
 /// Always there while it only opens: a view that comes and goes under the mouse ends its hovering.
 @ViewBuilder private func pin(_ q:Plan,_ active:Grip?)->some View{
  let head=q.head(p.at)
  if draft==nil,head >= -0.1,head<=q.w+0.1{
   let lo:CGFloat=0,hi=q.w,x=min(hi-0.8,max(lo+0.8,head)),on=turned(q),open:CGFloat=offers(q) && !on ? 1:0
   ZStack{
    Pin(x:x,lo:lo,hi:hi,open:open,gap:true,blade:on ? 1:0).fill(Color(hex:0x0a0f17).opacity(0.85))
    Pin(x:x,lo:lo,hi:hi,open:open,blade:on ? 1:0).fill(.white).shadow(color:.black.opacity(open>0 ? 0.8:0),radius:1.5)
   }.frame(width:q.w,height:q.h).offset(y:q.top)
   .animation(reduceMotion ? nil:.spring(response:0.24,dampingFraction:0.74),value:open).animation(turning,value:on)
  }
 }
 /// How much is cut away, under each grey clip.
 private func hidden(_ q:Plan)->some View{
  let seen=q.gaps.filter{$0.2>=0.05 && $0.1>0 && $0.0<q.w}.map{((max(0,$0.0)+min(q.w,$0.1))/2,$0.2)}
  var kept=[(CGFloat,Double)](),edge:CGFloat = -100
  let basket=basketPlace(q)
  for o in seen{let x=min(q.w-28,max(30,o.0));if x-edge>=68,x<=q.w-28,basket.map{abs($0-x)>=54} != false{kept.append((x,o.1));edge=x}}
  return ForEach(Array(kept.enumerated()),id:\.offset){_,o in
   Text(String(format:"−%.1f s",o.1)).font(.system(size:13,weight:.medium,design:.monospaced)).foregroundStyle(ivory.opacity(0.7)).fixedSize()
   .position(x:o.0,y:q.top+q.h+17)
  }.allowsHitTesting(false)
 }
 /// From where to where the chosen piece or grey part goes.
 private func choice(_ q:Plan)->(CGFloat,CGFloat)?{
  guard full,draft==nil else{return nil}
  if let g=p.editGap{let all=q.gaps;return all.indices.contains(g) ? (all[g].0,all[g].1):nil}
  guard q.cuts.pieces.count>1,let i=p.editPick,q.cuts.pieces.indices.contains(i) else{return nil}
  return q.spans[i]
 }
 private func basketPlace(_ q:Plan)->CGFloat?{
  guard let (a,b)=choice(q),b>0,a<q.w else{return nil}
  return min(q.w-20,max(20,(max(0,a)+min(q.w,b))/2))
 }
 /// Under the chosen piece, as under a loop: how far it goes, and the waste basket that takes it out.
 @ViewBuilder private func chosen(_ q:Plan)->some View{
  if let x=basketPlace(q),let (a,b)=choice(q){
   let grey=p.editGap != nil,l=max(0,a)+34,r=min(q.w,b)-34,what=grey ? "Take the grey away and close up":"Take this piece out"
   ZStack(alignment:.topLeading){
    Path{t in
     if x-18>l{t.move(to:CGPoint(x:l,y:17));t.addLine(to:CGPoint(x:x-18,y:17))}
     if r>x+18{t.move(to:CGPoint(x:x+18,y:17));t.addLine(to:CGPoint(x:r,y:17))}
    }.stroke(Self.tint.opacity(0.75),style:StrokeStyle(lineWidth:1.6,dash:[5,4])).allowsHitTesting(false)
    CaptionKey(symbol:"trash.fill",ink:Self.tint,label:what){p.deletePiece()}.help(what+"  (Delete)").position(x:x,y:17)
   }.frame(width:q.w,height:Wave.foot).offset(y:q.top+q.h)
  }
 }
 /// In the small window there is no other place for the keys than on the tape.
 private var bar:some View{
  HStack(spacing:13){
   if p.editSaving{EditWriting()}
   else{
    Button{p.addMark()}label:{Image(systemName:"bookmark").frame(width:18,height:18).contentShape(Rectangle())}.foregroundStyle(ivory).help("Mark this place  (B)").accessibilityLabel("Mark this place")
    Button{p.undoEdit()}label:{Image(systemName:"arrow.uturn.backward").frame(width:18,height:18).contentShape(Rectangle())}
    .foregroundStyle(ivory.opacity(p.editPast.isEmpty ? 0.3:1)).disabled(p.editPast.isEmpty).help("Undo  (⌘Z)").accessibilityLabel("Undo")
    Button{p.resetEdit()}label:{Word("Reset",cap:6.8)}.buttonStyle(LowKey(side:6,height:17)).padding(-2.5).disabled(!p.canReset).help("Back to the whole song, before any cut")
    Button{p.cancelEdit()}label:{Word("Cancel",cap:6.8)}.buttonStyle(LowKey(side:6,height:17)).padding(-2.5).help("Leave the song as it was  (Esc)")
    Button{p.askEdit()}label:{Word("DONE")}.buttonStyle(GlowKey(size:9.4,height:17,side:8)).accessibilityLabel("Done")
   }
  }.buttonStyle(.plain).font(.system(size:11,weight:.semibold)).padding(.horizontal,8).frame(height:24)
  .background(.black.opacity(0.86),in:RoundedRectangle(cornerRadius:4)).overlay(GlassEdge()).fixedSize()
 }
 private func clock(_ t:Double)->String{guard t.isFinite else{return ""};let v=Int((t*10).rounded());return String(format:"%d:%02d.%d",v/600,(v/10)%60,v%10)}
 private func help(_ g:Grip?)->String{
  switch g{
  case .edge(_,let side):return side==0 ? "Drag to change where this begins":"Drag to change where this ends"
  case .slip:return "Drag to move the piece along the song"
  case .blade:return blading ? "Click to cut  ·  B or Esc: the arrow again":"Cut here  (S)"
  default:return full ? "Click to move the playhead and choose a piece or a grey part · B: cut with the mouse · Hold T and drag to move a piece along the song":"Drag the edges to where the song should begin and end"
  }
 }
 /// What is cut away: a piece of blank material in the place of the sound.
 private func slug(_ ctx:GraphicsContext,_ r:CGRect){
  ctx.fill(Path(r),with:.color(Color(hex:0x4b4f53)))
  ctx.fill(Path(CGRect(x:r.minX,y:0,width:r.width,height:1)),with:.color(.white.opacity(0.16)))
  ctx.fill(Path(CGRect(x:r.minX,y:r.maxY-1.2,width:r.width,height:1.2)),with:.color(.black.opacity(0.4)))
 }
 private func place(_ q:Plan)->TapePlace{TapePlace(width:q.w,begin:q.begin,shown:q.d)}
 /// The piece that is chosen: when it was cut just now, as soon as the blade is through.
 private func chosenPiece(_ q:Plan)->Int?{full && !(seam(q.cuts) != nil && landed != p.slashed?.id) ? p.editPick:nil}
 private func ground(_ ctx:GraphicsContext,_ size:CGSize,_ q:Plan){
  let w=q.w,h=size.height,s=q.spans,full=full,pick=chosenPiece(q)
  guard !q.cuts.pieces.isEmpty,p.editWhole>0 else{return}
  var grid=Path()
  for i in 1..<4{let y=h*Double(i)/4;grid.move(to:CGPoint(x:0,y:y));grid.addLine(to:CGPoint(x:w,y:y))}
  ctx.stroke(grid,with:.color(ink.opacity(0.11)),lineWidth:0.6)
  for (i,e) in s.enumerated() where e.1>0 && e.0<w{
   let on=pick==i,box=Path(CGRect(x:e.0,y:0,width:max(0,e.1-e.0),height:h))
   ctx.fill(box,with:.color(on ? Self.tint.opacity(0.15):ink.opacity(0.055)))
  }
  for (i,g) in q.gaps.enumerated() where g.1-g.0>0.3 && g.1>0 && g.0<w{
   let box=CGRect(x:g.0,y:0,width:g.1-g.0,height:h);slug(ctx,box)
   if full,p.editGap==i{ctx.fill(Path(box),with:.color(Self.tint.opacity(0.2)));ctx.stroke(Path(box.insetBy(dx:0.75,dy:0.75)),with:.color(Self.tint),lineWidth:1.5)}
  }
 }
 /// The sound itself in one colour, or if there is none the chosen piece in its own.
 private func sound(_ ctx:GraphicsContext,_ size:CGSize,_ q:Plan,_ ink:Color?){
  let w=q.w,mid=size.height/2,pieces=q.cuts.pieces,whole=p.editWhole,peaks=p.peaks,n=peaks.count,bars=Int(w*1.5),pick=chosenPiece(q)
  guard !pieces.isEmpty,whole>0,n>0,ink != nil || pick != nil else{return}
  var all=Path()
  for k in 0..<bars{
   let x=Double(k)*w/Double(bars),at=q.t(x),wide=q.d/Double(bars)
   guard at>=0,at<whole,let i=pieces.firstIndex(where:{at>=$0.from && at<$0.to}),(pick==i)==(ink==nil) else{continue}
   let a=min(n-1,Int(at/whole*Double(n))),b=min(n,max(a+1,Int((at+wide)/whole*Double(n))))
   let height=max(0.6,Double(Player.level(peaks,a,b))*(mid-7));all.addRect(CGRect(x:x,y:mid-height,width:0.57,height:height*2))
  }
  ctx.fill(all,with:.color(ink ?? Self.tint))
 }
 private func marks(_ ctx:GraphicsContext,_ size:CGSize,_ q:Plan,_ active:Grip?){
  let w=q.w,h=size.height,s=q.spans,fresh=seam(q.cuts),full=full
  guard !q.cuts.pieces.isEmpty,p.editWhole>0 else{return}
  sound(ctx,size,q,nil)
  // [ and ]
  for (i,e) in s.enumerated(){
   for (side,x) in [(0,e.0),(1,e.1)]{
    let outermost=side==0 ? i==0:i==s.count-1
    guard x>=(-1),x<=w+1,fresh.map{($0==i && side==1) || ($0+1==i && side==0)} != true else{continue}
    if !full && !outermost{if side==1{ctx.fill(Path(CGRect(x:x-0.5,y:0,width:1,height:h)),with:.color(ink.opacity(0.5)))};continue}
    var hot=active == .edge(i,side)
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

private struct EditWriting:View{
 @Environment(\.caseID) private var skin
 private var ivory:Color{CaseStyle(skin).text}
 var body:some View{
  ProgressView().controlSize(.small);Text("Writing the file…").foregroundStyle(ivory).fixedSize()
  Button("Cancel"){Edit.stop()}.foregroundStyle(ivory).help("Stop writing; the song stays as it was")
 }
}
/// In full screen the keys of the edit stand where the loop is otherwise.
struct EditKeys:View{
 @Environment(\.caseID) private var skin
 private var ivory:Color{CaseStyle(skin).text}
 @ObservedObject var p:Player
 private func key(_ title:String,_ on:Bool=true,_ act:@escaping()->Void)->some View{
  Button(action:act){Word(title)}.buttonStyle(LowKey(side:13)).disabled(!on)
 }
 var body:some View{
  HStack(spacing:-2){
   if p.editSaving{HStack(spacing:12){EditWriting()}.padding(.horizontal,14).frame(height:36)}
   else{
    Button{p.undoEdit()}label:{Image(systemName:"arrow.uturn.backward").font(.system(size:14,weight:.semibold)).frame(width:18)}
    .buttonStyle(LowKey()).disabled(p.editPast.isEmpty).help("Undo  (⌘Z)").accessibilityLabel("Undo")
    key("RESET",p.canReset){p.resetEdit()}.help("Back to the whole song, before any cut").accessibilityLabel("Reset")
    key("CANCEL"){p.cancelEdit()}.help("Leave the song as it was  (Esc)").accessibilityLabel("Cancel")
    Button{p.askEdit()}label:{Word("DONE")}.buttonStyle(GlowKey(size:10.5,height:29,side:15)).padding(2.5).padding(.leading,2)
    .accessibilityLabel("Done")
   }
  }.buttonStyle(.plain).fixedSize()
 }
}
