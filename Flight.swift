import AppKit
import Metal
import ScreenCaptureKit

// The change between the small window and full screen.
// macOS would pull the picture of a tall window into a wide one. Here the window is taken apart and put together again: the
// panels and the glass boxes grow (see `Surfaces`), and what stands on them travels at its own size from where it was to
// where it will be. The play key leaves the display for the lower row, the mixer comes in as the display makes room, the
// library slides out from under the deck. The pieces are cut from photographs of the window in both arrangements, along the
// places the views themselves report (see `Parts`). The window server runs the whole movement.
// Full screen is a space of its own. While macOS changes the space, about half a second, it shows a window as it was at the
// beginning unless one insists: see `alive`. That takes a main thread with time, so the laborious steps lie outside:
// on the way in the movement starts first, on the desktop, and the space changes once the new arrangement is photographed;
// on the way out the desktop has to appear behind it, so the window is arranged first and moves then.
// If a picture is missing, or motion is reduced, macOS does it its own way.
let barHeight:CGFloat=44
/// The window in one arrangement: its place on the screen and those of its parts, measured from its upper left corner.
struct Scene{
 let frame:CGRect;var parts:[String:CGRect]
 var complete:Bool{["source","deck","shelf","display","wave","banner"].allSatisfy{parts[$0] != nil}}
}
struct Shot{let image:CGImage,scene:Scene}
/// What the photographs do not show: the banner without the logo, the logo, and where the pin is on the waveform (0 to 1).
struct Extras{var film:CGImage?,logo:CGImage?,pin:CGFloat?}

/// Something that is drawn anew for every frame, too faint to be seen. See `Stage.alive`.
private final class Pulse{
 static let device=MTLCreateSystemDefaultDevice(),queue=device?.makeCommandQueue()
 let layer=CAMetalLayer()
 private let lock=NSLock();private var on=true
 private var going:Bool{lock.lock();defer{lock.unlock()};return on}
 func stop(){lock.lock();on=false;lock.unlock()}
 init(){
  layer.device=Pulse.device;layer.pixelFormat = .bgra8Unorm;layer.isOpaque=false;layer.drawableSize=CGSize(width:64,height:64);layer.frame=CGRect(x:40,y:140,width:32,height:32)
  guard let queue=Pulse.queue else{return}
  Thread.detachNewThread{[self] in
   var odd=false;let end=CACurrentMediaTime()+4
   while going,CACurrentMediaTime()<end{autoreleasepool{
    guard let next=layer.nextDrawable(),let work=queue.makeCommandBuffer() else{usleep(8000);return}
    odd.toggle();let pass=MTLRenderPassDescriptor(),a=pass.colorAttachments[0]!
    a.texture=next.texture;a.loadAction = .clear;a.storeAction = .store;a.clearColor=MTLClearColor(red:0,green:0,blue:0,alpha:odd ? 0.004:0.008)
    work.makeRenderCommandEncoder(descriptor:pass)?.endEncoding();work.present(next);work.commit()
   }}
  }
 }
}
/// A clear window over the whole screen that carries the pictures while the real window changes behind it.
final class Stage{
 static let time=0.64
 /// The first moments of the movement, less than a hundredth of the way, are left out: it answers sooner.
 private static let ahead=0.04
 private static let curve=CAMediaTimingFunction(controlPoints:0.4,0,0.1,1)
 let window:NSWindow
 private let root=CALayer(),still=CALayer()
 private let screen:CGRect,display:NSScreen
 init(_ screen:NSScreen){
  self.screen=screen.frame;display=screen
  window=NSWindow(contentRect:screen.frame,styleMask:.borderless,backing:.buffered,defer:false)
  window.isReleasedWhenClosed=false;window.isOpaque=false;window.backgroundColor = .clear;window.hasShadow=false
  window.ignoresMouseEvents=true;window.animationBehavior = .none;window.isExcludedFromWindowsMenu=true
  window.level=NSWindow.Level(rawValue:NSWindow.Level.mainMenu.rawValue+1)
  window.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
  window.setAccessibilityElement(false)
  let view=NSView(frame:CGRect(origin:.zero,size:screen.frame.size))
  view.wantsLayer=true;window.contentView=view;view.layer?.addSublayer(root)
 }
 var place:CGRect{screen}
 /// From screen coordinates to the stage.
 private func place(_ r:CGRect)->CGRect{r.offsetBy(dx:-screen.minX,dy:-screen.minY)}
 /// Lies exactly over the window, so nothing seems to happen yet.
 func cover(_ shot:Shot){
  CATransaction.begin();CATransaction.setDisableActions(true)
  root.frame=CGRect(origin:.zero,size:screen.size);still.contents=shot.image;still.frame=place(shot.scene.frame);root.addSublayer(still)
  let p=Pulse();pulse=p;window.contentView?.layer?.addSublayer(p.layer)
  CATransaction.commit();CATransaction.flush()
  window.orderFrontRegardless()
 }
 /// While the space changes, macOS shows a window as it was at the beginning, movement and all. Not so if two things come
 /// together: its frame changes (here by a point beyond the right edge of the screen, in time with the display) and
 /// something in it is drawn by Metal all the time (`Pulse`). Neither is enough alone: tried with the times at which the
 /// display itself says it showed a frame.
 var alive=false{didSet{
  guard alive != oldValue else{return}
  link?.invalidate();link=nil
  if alive{link=display.displayLink(target:self,selector:#selector(tick));link?.preferredFrameRateRange=CAFrameRateRange(minimum:60,maximum:120,preferred:120);link?.add(to:.main,forMode:.common)}
  else{window.setFrame(screen,display:false)}
 }}
 private var link:CADisplayLink?,odd=false,pulse:Pulse?
 @objc private func tick(_ link:CADisplayLink){beat()}
 /// Holds the main thread, so that nothing else gets in between, but lets the pictures move.
 func hold(until ready:()->Bool,atMost time:Double){
  let end=CACurrentMediaTime()+time
  while !ready(),CACurrentMediaTime()<end{beat();CATransaction.flush();usleep(4000)}
 }
 private func beat(){odd.toggle();var f=screen;f.size.width+=odd ? 1:2;window.setFrame(f,display:false)}
 private var start=0.0
 private func move(_ layer:CALayer,_ key:String,_ from:Any,_ to:Any,delay:Double=0,time:Double=Stage.time,curve:CAMediaTimingFunction=Stage.curve){
  let a=CABasicAnimation(keyPath:key)
  a.fromValue=from;a.toValue=to;a.beginTime=start+delay;a.duration=time;a.timingFunction=curve;a.fillMode = .both;a.isRemovedOnCompletion=false
  layer.add(a,forKey:key);layer.setValue(to,forKeyPath:key)
 }
 /// A layer and its place in the window in both arrangements.
 private struct Node{let layer:CALayer,small:CGRect,wide:CGRect}
 private enum Pin{case lead,middle,trail}
 private enum Cut{case plain,soft,round(CGFloat),disc,lifted}
 private var small=Scene(frame:.zero,parts:[:]),wide=Scene(frame:.zero,parts:[:]),expanding=true
 private func pick<T>(_ s:T,_ w:T)->(T,T){expanding ? (s,w):(w,s)}
 private static let solid=CGColor(gray:0,alpha:1),clear=CGColor(gray:0,alpha:0),dissolve=CAMediaTimingFunction(name:.easeInEaseOut)
 private static let ground=CGColor(srgbRed:25/255,green:23/255,blue:21/255,alpha:1)
 /// Puts a layer into another one and sends it on its way. Places are measured from above, layers from below.
 @discardableResult private func put(_ layer:CALayer,_ s:CGRect,_ w:CGRect,in home:Node)->Node{
  func own(_ r:CGRect,_ h:CGRect)->CGRect{CGRect(x:r.minX-h.minX,y:h.maxY-r.maxY,width:r.width,height:r.height)}
  let way=pick(own(s,home.small),own(w,home.wide));travel(layer,way.0,way.1);home.layer.addSublayer(layer);return Node(layer:layer,small:s,wide:w)
 }
 private func travel(_ layer:CALayer,_ from:CGRect,_ to:CGRect){
  layer.anchorPoint = .zero
  move(layer,"position",from.origin,to.origin);move(layer,"bounds",CGRect(origin:.zero,size:from.size),CGRect(origin:.zero,size:to.size))
 }
 private func box(_ s:CGRect,_ w:CGRect,in home:Node,radius:CGFloat=0)->Node{let l=CALayer();l.masksToBounds=true;l.cornerRadius=radius;return put(l,s,w,in:home)}
 private func picture(_ image:CGImage)->CALayer{let l=CALayer();l.contents=image;l.contentsGravity = .resize;l.edgeAntialiasingMask=[];return l}
 private func unit(_ r:CGRect,_ whole:CGSize)->CGRect{CGRect(x:r.minX/whole.width,y:1-r.maxY/whole.height,width:r.width/whole.width,height:r.height/whole.height)}
 /// A small picture whose corners keep their size, `border` points wide, while its middle is pulled to any length.
 private func frame(_ image:CGImage,_ border:CGFloat)->CALayer{
  let l=picture(image),w=CGFloat(image.width),h=CGFloat(image.height);l.contentsScale=2
  l.contentsCenter=CGRect(x:(w/2-0.5)/w,y:(h/2-0.5)/h,width:1/w,height:1/h);return l
 }

 /// One of the two photographs.
 private struct Leaf{let image:CGImage,isWide:Bool}
 /// What lies on a panel, from below: what the wide photograph fills (`wide`), everything from the small one (`small`), what
 /// only the wide window has (`guests`), the writing and the travellers from the wide photograph (`loose`), the travellers
 /// from the small one (`free`). The two photographs show a thing at the same place and in the same size at any moment, so
 /// one does not see how one takes over from the other.
 private enum Sheet:Int,CaseIterable{case wide,small,guests,loose,free}
 private var panels=[Node](),sheets=[[Node]](),extras=Extras()
 private func scene(_ isWide:Bool)->Scene{isWide ? wide:small}
 private func cut(_ leaf:Leaf,_ area:CGRect,_ kind:Cut)->CALayer?{
  let size=scene(leaf.isWide).frame.size,scale=CGFloat(leaf.image.width)/size.width
  guard area.width>0,area.height>0 else{return nil}
  switch kind{
  case .lifted:
   guard let own=lifted(leaf.image,CGRect(x:area.minX*scale,y:area.minY*scale,width:area.width*scale,height:area.height*scale)) else{return nil}
   return picture(own)
  case .plain,.soft:let l=picture(leaf.image);l.contentsRect=unit(area,size);return l
  case .round(let r):let l=picture(leaf.image);l.contentsRect=unit(area,size);l.cornerRadius=r;l.masksToBounds=true;return l
  case .disc:let l=picture(leaf.image);l.contentsRect=unit(area,size);l.masksToBounds=true;return l
  }
 }
 /// Where something of this size lies if it is as high as `r` and pinned to one of its sides.
 private func fitted(_ size:CGSize,_ r:CGRect,_ pin:Pin)->CGRect{
  let k=size.height>0 ? r.height/size.height:1,w=size.width*k
  return CGRect(x:pin == .lead ? r.minX:pin == .trail ? r.maxX-w:r.midX-w/2,y:r.minY,width:w,height:r.height)
 }
 /// A part that keeps its size, or changes it as much as the part itself does. `s` and `w` say where it comes from or goes
 /// to if one of the arrangements does not have it.
 private func part(_ name:String,_ kind:Cut,_ leaf:Leaf,_ pin:Pin = .lead,in home:Node,small s:CGRect?=nil,wide w:CGRect?=nil){
  var margin:CGFloat=0;if case .lifted=kind{margin=2} // the ground is measured above and below it
  guard let own=scene(leaf.isWide).parts[name],let s=small.parts[name] ?? s,let w=wide.parts[name] ?? w,own.width>0.5,own.height>1 else{return}
  let area=own.insetBy(dx:-margin,dy:-margin)
  guard let l=cut(leaf,area,kind) else{return}
  let a=(leaf.isWide ? fitted(own.size,s,pin):s),b=(leaf.isWide ? w:fitted(own.size,w,pin))
  put(l,a.insetBy(dx:-margin*a.height/own.height,dy:-margin*a.height/own.height),b.insetBy(dx:-margin*b.height/own.height,dy:-margin*b.height/own.height),in:home)
  if case .disc=kind{let r=pick((a.height/2+margin*a.height/own.height),(b.height/2+margin*b.height/own.height));move(l,"cornerRadius",r.0,r.1)}
 }
 /// What lies in a box: the beginning stays at its left side, the last `trail` points at its right side. Nothing is pulled.
 private func content(_ name:String,trail:CGFloat,_ leaf:Leaf,in home:Node){
  // without the edge of the box, which grows by itself
  guard let s=small.parts[name]?.insetBy(dx:1.5,dy:1.5),let w=wide.parts[name]?.insetBy(dx:1.5,dy:1.5),s.height>1,w.height>1 else{return}
  let own=leaf.isWide ? w:s,room=box(s,w,in:home,radius:3),over:CGFloat=14
  let first=CGRect(x:own.minX,y:own.minY,width:own.width-trail+over,height:own.height),last=CGRect(x:own.maxX-trail,y:own.minY,width:trail,height:own.height)
  if let l=cut(leaf,first,.plain){put(l,CGRect(origin:s.origin,size:first.size),CGRect(origin:w.origin,size:first.size),in:room)}
  guard let l=cut(leaf,last,.plain) else{return}
  put(l,CGRect(x:s.maxX-trail,y:s.minY,width:trail,height:last.height),CGRect(x:w.maxX-trail,y:w.minY,width:trail,height:last.height),in:room)
  let fade=CAGradientLayer();fade.startPoint=CGPoint(x:0,y:0.5);fade.endPoint=CGPoint(x:1,y:0.5);fade.colors=[Stage.clear,Stage.solid];fade.locations=[0,NSNumber(value:Double(over/trail))]
  fade.frame=CGRect(origin:.zero,size:last.size);l.mask=fade
 }
 /// The keys of the playlists: each goes to its place by itself, seen through the tray they lie in.
 private func keys(_ leaf:Leaf,in home:Node){
  if let s=small.parts["keys"],let w=wide.parts["keys"],s.height>1,w.height>1{
   let room=box(s,w,in:home,radius:3),tray=leaf.isWide ? w:s
   for (name,own) in scene(leaf.isWide).parts where name.hasPrefix("key."){
    guard let a=small.parts[name],let b=wide.parts[name] else{continue}
    let seen=own.intersection(tray);guard seen.width>1,seen.height>1 else{continue} // the photograph shows no more of it
    func same(_ r:CGRect)->CGRect{let k=r.width/own.width;return CGRect(x:r.minX+(seen.minX-own.minX)*k,y:r.minY+(seen.minY-own.minY)*k,width:seen.width*k,height:seen.height*k)}
    if let l=cut(leaf,seen,.plain){l.minificationFilter = .trilinear;put(l,same(a),same(b),in:room)}
   }
  }
  bar("newlist",10,30,10,leaf,in:home)
 }
 /// A bar with writing at both ends and in the middle. Only the plain stretches between them give.
 private func bar(_ name:String,_ lead:CGFloat,_ middle:CGFloat,_ trail:CGFloat,_ leaf:Leaf,in home:Node){
  guard let s=small.parts[name],let w=wide.parts[name],s.height>1,w.height>1 else{return}
  func cuts(_ r:CGRect)->[CGFloat]{[r.minX,r.minX+lead,max(r.minX+lead,r.midX-middle/2),min(r.maxX-trail,r.midX+middle/2),r.maxX-trail,r.maxX]}
  let a=cuts(s),b=cuts(w),own=leaf.isWide ? b:a,r=leaf.isWide ? w:s
  for i in 0..<5 where own[i+1]-own[i]>0.5{
   if let l=cut(leaf,CGRect(x:own[i],y:r.minY,width:own[i+1]-own[i],height:r.height),.plain){put(l,CGRect(x:a[i],y:s.minY,width:max(0,a[i+1]-a[i]),height:s.height),CGRect(x:b[i],y:w.minY,width:max(0,b[i+1]-b[i]),height:w.height),in:home)}
  }
 }
 /// The waveform gets longer, the pin does not get thicker.
 private func trace(_ leaf:Leaf,in home:Node){
  guard let s=small.parts["plot"],let w=wide.parts["plot"],let bs=small.parts["wave"],let bw=wide.parts["wave"] else{return}
  let room=box(bs,bw,in:home,radius:4),own=leaf.isWide ? w:s,half:CGFloat=6.5,flag:CGFloat=13
  func tile(_ of:(CGRect)->CGRect){if let l=cut(leaf,of(own),.plain){l.minificationFilter = .trilinear;put(l,of(s),of(w),in:room)}}
  if leaf.isWide,bw.maxY-w.maxY-1>1,let l=cut(leaf,CGRect(x:w.minX,y:w.maxY,width:w.width,height:bw.maxY-w.maxY-1),.plain){ // the captions below
   let h=bw.maxY-w.maxY-1;put(l,CGRect(x:s.minX,y:s.maxY,width:s.width,height:h),CGRect(x:w.minX,y:w.maxY,width:w.width,height:h),in:room)
  }
  // above: the tags of the marks only move, what is between them gives
  let high=own.minY-(leaf.isWide ? bw:bs).minY-1
  if high>4{
   let there=(leaf.isWide ? small:wide).parts
   let tags=scene(leaf.isWide).parts.filter{$0.key.hasPrefix("tag.") && there[$0.key] != nil}.sorted{$0.value.minX<$1.value.minX}
   func edges(_ r:CGRect,_ parts:[String:CGRect])->[CGFloat]{[r.minX]+tags.flatMap{t in let x=parts[t.key]!.midX,half=t.value.width/2+2;return [x-half,x+half]}+[r.maxX]}
   let mine=edges(own,scene(leaf.isWide).parts),a=edges(s,small.parts),b=edges(w,wide.parts)
   for i in Array(stride(from:0,to:mine.count-1,by:2))+Array(stride(from:1,to:mine.count-1,by:2)) where mine[i+1]-mine[i]>0.5{
    if let l=cut(leaf,CGRect(x:mine[i],y:own.minY-high,width:mine[i+1]-mine[i],height:high),.plain){
     put(l,CGRect(x:a[i],y:s.minY-high,width:max(0,a[i+1]-a[i]),height:high),CGRect(x:b[i],y:w.minY-high,width:max(0,b[i+1]-b[i]),height:high),in:room)
    }
   }
  }
  guard let pin=extras.pin,pin>=0,pin<=1 else{tile{$0};return}
  func x(_ r:CGRect)->CGFloat{min(r.maxX-half,max(r.minX+half,r.minX+pin*r.width))}
  tile{CGRect(x:$0.minX,y:$0.minY,width:x($0)-half-$0.minX,height:$0.height)}
  tile{CGRect(x:x($0)+half,y:$0.minY,width:$0.maxX-x($0)-half,height:$0.height)}
  tile{CGRect(x:x($0)-half,y:$0.minY+flag,width:2*half,height:$0.height-flag)}
  tile{CGRect(x:x($0)-half,y:$0.minY,width:2*half,height:flag)}
 }
 /// Everything that is cut from one photograph.
 private func fill(_ leaf:Leaf){
  func on(_ panel:Int,_ wide:Sheet,_ small:Sheet = .small)->Node{sheets[panel][(leaf.isWide ? wide:small).rawValue]}
  let top=on(0,.loose),shelf=on(1,.loose),source=on(2,.loose),deck=on(3,.loose),free=on(3,.loose,.free),guests=on(3,.guests)
  let ds=deck.small,dw=deck.wide,s=small.parts,w=wide.parts
  // the bar: keys, meter, style knob
  let a=small.frame.width,b=wide.frame.width
  for (x,y,length) in [(0,0,118),(a/2-40,b/2-40,80),(a-52,b-52,52)] as [(CGFloat,CGFloat,CGFloat)]{
   if let l=cut(leaf,CGRect(x:leaf.isWide ? y:x,y:0,width:length,height:barHeight),.plain){put(l,CGRect(x:x,y:0,width:length,height:barHeight),CGRect(x:y,y:0,width:length,height:barHeight),in:top)}
  }
  part("library",.lifted,leaf,in:shelf);part("search",.round(5),leaf,.trail,in:shelf);part("autoplay",.round(2),leaf,.trail,in:shelf);keys(leaf,in:on(1,.wide))
  content("list",trail:172,leaf,in:on(1,.wide))
  if extras.film==nil{ // a video, or no film
   if let bs=s["banner"],let bw=w["banner"]{
    let room=box(bs,bw,in:on(2,.wide),radius:4),own=leaf.isWide ? bw:bs
    func across(_ r:CGRect)->CGRect{let h=r.width*own.height/max(1,own.width);return CGRect(x:r.minX,y:r.midY-h/2,width:r.width,height:h)}
    if let fs=s["film"],let fw=w["film"]{ // the video grows, the logo beside it only moves
     let dark=CALayer();dark.backgroundColor=Stage.solid;put(dark,bs,bw,in:room)
     if let l=cut(leaf,leaf.isWide ? fw:fs,.plain){l.minificationFilter = .trilinear;put(l,fs,fw,in:room)}
     part("logo",.lifted,leaf,in:room,small:CGRect(x:bs.minX+14,y:bs.midY-28,width:56,height:56))
    }else if let l=cut(leaf,own,.plain){l.minificationFilter = .trilinear;put(l,across(bs),across(bw),in:room)}
   }
  }
  if s["status"] != nil,w["status"] != nil{bar("status",170,0,150,leaf,in:source)}else{part("linkicon",.lifted,leaf,in:source);part("linktext",.lifted,leaf,in:source);for name in ["paste","fresh","video","details","rule","open","retry"]{part(name,.lifted,leaf,.trail,in:source)}}
  part("format",.lifted,leaf,in:source);part("type",.round(4),leaf,in:source);bar("download",56,170,56,leaf,in:source)
  part("preview",.round(8),leaf,in:source)
  // the display and the waveform; where the display makes room the mixer comes in, fixed to its right end
  part("record",Look.now.round ? .disc:.round(5),leaf,in:deck);part("kind",.lifted,leaf,in:deck);part("title",.lifted,leaf,in:deck);part("artist",.lifted,leaf,in:deck)
  trace(leaf,in:on(3,.wide))
  guard let display=s["display"],let shown=w["display"],let play=s["play"] else{return}
  if let r=s["gain"]{part("gain",.lifted,leaf,.trail,in:deck,wide:CGRect(x:shown.maxX-(display.maxX-r.minX),y:shown.midY-r.height/2,width:r.width,height:r.height))}
  for name in Slot.allCases.map(\.part){if let r=w[name]{part(name,.plain,leaf,.trail,in:guests,small:CGRect(x:ds.maxX+r.minX-shown.maxX,y:ds.minY+r.minY-dw.minY,width:r.width,height:r.height))}}
  for name in ["zoomword","zoom","mark","loop"]{if let r=w[name]{ // up from below the edge
   part(name,name=="zoomword" ? .lifted:.round(4),leaf,in:guests,small:CGRect(x:name=="loop" ? ds.maxX-(dw.maxX-r.minX):r.minX-dw.minX+ds.minX,y:ds.maxY+8+r.minY-(w["zoom"]?.minY ?? r.minY),width:r.width,height:r.height))
  }}
  for name in ["back","forward"]{part(name,.disc,leaf,.middle,in:guests,small:play)} // out from behind the play key
  part("play",.disc,leaf,.middle,in:free);part("time",.round(3),leaf,.middle,in:free)
 }
 /// Takes the window apart. It sets off at once with the picture of what is there now; `join` brings the other one in.
 func fly(_ image:CGImage,small:Scene,wide:Scene,expanding:Bool,_ looks:Surfaces,_ extras:Extras=Extras(),done:@escaping()->Void){
  var small=small
  if small.parts["list"]==nil,wide.parts["list"] != nil,let r=small.parts["shelf"]{small.parts["list"]=CGRect(x:r.minX+12,y:r.maxY-14,width:r.width-24,height:0)} // an empty library shows its glass only when there is room
  self.small=small;self.wide=wide;self.expanding=expanding;self.extras=extras
  let a=place(small.frame),b=place(wide.frame),way=pick(a,b)
  CATransaction.begin();CATransaction.setDisableActions(true)
  start=root.convertTime(CACurrentMediaTime(),from:nil)-Stage.ahead
  let body=CALayer(),glow=CALayer(),round:CGFloat=16
  let line=(CGPath(roundedRect:CGRect(origin:.zero,size:a.size),cornerWidth:round,cornerHeight:round,transform:nil),CGPath(roundedRect:CGRect(origin:.zero,size:b.size),cornerWidth:0.01,cornerHeight:0.01,transform:nil))
  glow.shadowColor=Stage.solid;glow.shadowRadius=24;glow.shadowOffset=CGSize(width:0,height:-14)
  travel(glow,way.0,way.1);let path=pick(line.0,line.1);move(glow,"shadowPath",path.0,path.1);let dark=pick(Float(0.5),Float(0));move(glow,"shadowOpacity",dark.0,dark.1)
  body.backgroundColor=Stage.ground;body.masksToBounds=true
  travel(body,way.0,way.1);let corner=pick(round,CGFloat(0));move(body,"cornerRadius",corner.0,corner.1)
  root.addSublayer(glow);root.addSublayer(body)
  let window=Node(layer:body,small:CGRect(origin:.zero,size:a.size),wide:CGRect(origin:.zero,size:b.size))
  panels=[box(CGRect(x:0,y:0,width:a.width,height:barHeight),CGRect(x:0,y:0,width:b.width,height:barHeight),in:window)]
  for name in ["shelf","source","deck"]{panels.append(panel(name,looks,in:window))}
  // boxes first, then what lies in them
  for (name,home) in [("list",panels[1]),("rack",panels[1]),("banner",panels[2]),("link",panels[2]),("display",panels[3]),("wave",panels[3])]{
   if let s=small.parts[name],let w=wide.parts[name],max(s.height,w.height)>1{put(frame(looks.glass,2),s.insetBy(dx:-2,dy:-2),w.insetBy(dx:-2,dy:-2),in:home)}
  }
  if let film=extras.film,let s=small.parts["banner"],let w=wide.parts["banner"]{ // a low window has no room for it: then it opens
   let l=picture(film);l.contentsGravity = .resizeAspectFill;l.masksToBounds=true;l.cornerRadius=4;l.minificationFilter = .trilinear;let room=put(l,s,w,in:panels[2])
   if let logo=extras.logo,let p=small.parts["logo"],let q=wide.parts["logo"]{put(picture(logo),p,q,in:room)}
   put(frame(looks.line,0),s,w,in:panels[2])
  }
  sheets=panels.map{home in Sheet.allCases.map{_ in put(CALayer(),home.small,home.wide,in:home)}}
  fill(Leaf(image:image,isWide:!expanding))
  if b.maxY<screen.height{ // beside the camera full screen is black; on the desktop the menu bar is there
   let top=CALayer();top.backgroundColor=Stage.solid;top.frame=CGRect(x:0,y:b.maxY,width:screen.width,height:screen.height-b.maxY);root.addSublayer(top)
   let shade=pick(Float(0),Float(1));move(top,"opacity",shade.0,shade.1,delay:expanding ? 0.3:0.04,time:0.28,curve:Stage.dissolve)
  }
  still.removeFromSuperlayer()
  CATransaction.commit();CATransaction.flush()
  DispatchQueue.main.asyncAfter(deadline:.now()+Stage.time-Stage.ahead+0.02,execute:done)
 }
 /// The metal of a panel: its grain keeps its size, its light and its edge follow.
 private func panel(_ name:String,_ looks:Surfaces,in window:Node)->Node{
  let s=small.parts[name] ?? .zero,w=wide.parts[name] ?? .zero,low:CGFloat=name=="shelf" ? 16:6
  let shade=CALayer();shade.shadowColor=Stage.solid;shade.shadowOpacity=0.85;shade.shadowRadius=2;shade.shadowOffset=CGSize(width:0,height:-2)
  put(shade,s,w,in:window)
  let lines=pick(CGPath(roundedRect:CGRect(origin:.zero,size:s.size),cornerWidth:min(low,s.height/2),cornerHeight:min(low,s.height/2),transform:nil),CGPath(roundedRect:CGRect(origin:.zero,size:w.size),cornerWidth:6,cornerHeight:6,transform:nil));move(shade,"shadowPath",lines.0,lines.1)
  let outer=box(s,w,in:window),node=box(s,w,in:outer,radius:6)
  outer.layer.maskedCorners=[.layerMinXMinYCorner,.layerMaxXMinYCorner];let r=pick(low,CGFloat(6));move(outer.layer,"cornerRadius",r.0,r.1)
  node.layer.maskedCorners=low>6 ? [.layerMinXMaxYCorner,.layerMaxXMaxYCorner]:[.layerMinXMinYCorner,.layerMaxXMinYCorner,.layerMinXMaxYCorner,.layerMaxXMaxYCorner]
  let metal=picture(looks.metal),full=looks.size
  func seen(_ r:CGRect)->CGRect{CGRect(x:0,y:1-r.height/full.height,width:r.width/full.width,height:r.height/full.height)}
  put(metal,s,w,in:node);let part=pick(seen(s),seen(w));move(metal,"contentsRect",part.0,part.1)
  if let age=looks.age[name]{put(picture(age),s,w,in:node)}
  let light=CAGradientLayer();light.startPoint=CGPoint(x:0.5,y:1);light.endPoint=CGPoint(x:0.5,y:0)
  light.colors=[CGColor(gray:1,alpha:0.16),CGColor(gray:0.5,alpha:0),CGColor(gray:0,alpha:0.12)];put(light,s,w,in:node)
  put(frame(looks.edge,0),s,w,in:node)
  if low>6{let bow=frame(looks.round,0);put(bow,s,w,in:node);let seen=pick(Float(1),Float(0));move(bow,"opacity",seen.0,seen.1)}
  if name=="shelf"{bend([shade,outer.layer],s,w)}
  return node
 }
 /// The library lies lowest. It goes up a little later than to the side, so that it comes out from under the other two.
 private func bend(_ layers:[CALayer],_ s:CGRect,_ w:CGRect){
  let by=CGPoint(x:0,y:-(s.minY-w.minY)*0.45)
  let steps=48
  let way=(0...steps).map{i->NSValue in let p=Stage.curve.at(Double(i)/Double(steps)),k=CGFloat(p*(1-p));return NSValue(point:CGPoint(x:by.x*k,y:by.y*k))}
  for l in layers{
   let a=CAKeyframeAnimation(keyPath:"position");a.values=way;a.isAdditive=true;a.beginTime=start;a.duration=Stage.time;a.isRemovedOnCompletion=true;l.add(a,forKey:"bend")
  }
 }
 /// The picture of the new arrangement. May be called on any thread, so that a busy app does not hold it up.
 func join(_ image:CGImage){
  CATransaction.begin();CATransaction.setDisableActions(true)
  let late=max(0,root.convertTime(CACurrentMediaTime(),from:nil)-start)
  fill(Leaf(image:image,isWide:expanding))
  func fade(_ sheet:Sheet,in yes:Bool){for p in sheets{move(p[sheet.rawValue].layer,"opacity",yes ? 0:1,yes ? 1:0,delay:late+(yes ? 0:0.05),time:yes ? 0.08:0.1,curve:Stage.dissolve)}}
  for sheet:Sheet in expanding ? [.wide,.guests,.loose]:[.small,.free]{fade(sheet,in:true)}
  for sheet:Sheet in expanding ? [.small,.free]:[.loose]{fade(sheet,in:false)}
  CATransaction.commit();CATransaction.flush()
 }
 /// The real window is back underneath: let it through.
 func leave(){
  alive=false;CATransaction.begin();start=root.convertTime(CACurrentMediaTime(),from:nil)
  move(root,"opacity",1,0,time:0.14,curve:CAMediaTimingFunction(name:.easeInEaseOut));CATransaction.commit()
  DispatchQueue.main.asyncAfter(deadline:.now()+0.18){self.pulse?.stop();self.pulse=nil;self.window.orderOut(nil)}
 }
}

private extension CAMediaTimingFunction{
 /// How far the movement is at a moment, both from 0 to 1.
 func at(_ time:Double)->Double{
  var c=[Float](repeating:0,count:4);getControlPoint(at:1,values:&c[0]);c.withUnsafeMutableBufferPointer{getControlPoint(at:2,values:$0.baseAddress!+2)}
  func f(_ a:Float,_ b:Float,_ t:Double)->Double{let u=1-t;return 3*u*u*t*Double(a)+3*u*t*t*Double(b)+t*t*t}
  var lo=0.0,hi=1.0;for _ in 0..<30{let m=(lo+hi)/2;if f(c[0],c[2],m)<time{lo=m}else{hi=m}}
  return f(c[1],c[3],(lo+hi)/2)
 }
}
extension Notification.Name{
 static let newSurfaces=Notification.Name("TurnaroundNewSurfaces")
 /// The window is about to be arranged for full screen, before macOS says so; or it stays small after all.
 static let willWiden=Notification.Name("TurnaroundWillWiden"),staysSmall=Notification.Name("TurnaroundStaysSmall")
}
final class Flight{
 private weak var window:ChassisWindow?
 private var camera:Any?
 private var stage:Stage?
 private var first:Shot?,looks:Surfaces?,extras=Extras(),listener:Any?
 /// Asked for at the beginning of a flight.
 var outside:(()->Extras)?
 private var home:CGRect? // of the small window, while it is in full screen; macOS itself saw it only after it had grown
 private(set) var busy=false{didSet{if busy != oldValue{unseen?(busy)}}}
 /// Told when the window is out of sight and when it is back. It should not draw then: while the space changes macOS does not
 /// give back its surfaces, and SwiftUI would wait for them, 60 ms for every drawing of the waveform.
 var unseen:((Bool)->Void)?
 private var arrived=false,flown=false // macOS has changed the space; the pictures are at their places
 private var waiting=false // for macOS to begin
 private var landed:(()->Void)?
 /// Waits until the pictures are gone and the real window shows again.
 func whenLanded(_ then:@escaping()->Void){if busy{landed=then}else{then()}}
 /// Where the window lies in full screen. Beside a camera it ends below the menu bar, which is a point taller than the camera.
 static func whole(_ screen:NSScreen)->CGRect{
  var f=screen.frame;if screen.safeAreaInsets.top>0{f.size.height=min(f.height-screen.safeAreaInsets.top,screen.visibleFrame.maxY-f.minY)};return f
 }
 /// Out of sight, but not off the screen: a window that touches no display cannot be photographed. One point of its round
 /// corner, which is clear, stays in a corner of the screen where no other display begins.
 static func corner(_ size:CGSize,_ screen:NSScreen?)->CGRect{
  guard let screen else{return CGRect(origin:.zero,size:size)}
  let s=screen.frame,others=NSScreen.screens.filter{$0 != screen}.map(\.frame)
  let spots=[(s.maxX-1,s.minY-size.height+1),(s.minX-size.width+1,s.minY-size.height+1),(s.maxX-1,s.maxY-1),(s.minX-size.width+1,s.maxY-1)].map{CGRect(x:$0.0,y:$0.1,width:size.width,height:size.height)}
  return spots.first{spot in !others.contains{$0.intersects(spot)}} ?? spots[0]
 }
 /// The windows that take part, or macOS slides the others away with the space they lie in. None: macOS does it its own way.
 func cast(entering:Bool)->[NSWindow]?{
  if waiting,let window,let stage{return [window,stage.window]}
  if entering{home=nil;return nil}
  return home==nil ? nil:window.map{[$0]}
 }

 init(_ window:ChassisWindow){self.window=window}
 /// The app may photograph its own windows without permission; finding the window takes a moment, so do it before it is needed.
 func warm(){
  _=Pulse.queue;paint();if #available(macOS 14.4,*){Task{@MainActor in _=await self.find()}}
  listener=NotificationCenter.default.addObserver(forName:.newSurfaces,object:nil,queue:.main){[weak self] _ in DispatchQueue.main.async{self?.paint()}}
 }
 /// The surfaces in the size of the largest panel.
 private func paint(){MainActor.assumeIsolated{
  let skin=CaseStyle(UserDefaults.standard.object(forKey:"caseHardware") as? Int ?? 3).id
  let sizes=NSScreen.screens.map{Flight.whole($0).size}+[window?.frame.size ?? .zero],size=CGSize(width:sizes.map(\.width).max() ?? 1728,height:max(560,(sizes.map(\.height).max() ?? 1084)*0.62))
  if looks?.skin != skin || looks?.size != size{looks=Surfaces.draw(skin,size)}
 }}
 @available(macOS 14.4,*) @MainActor private func find() async->SCContentFilter?{
  if let f=camera as? SCContentFilter{return f}
  guard let window,let list=try? await SCShareableContent.currentProcess,let me=list.windows.first(where:{$0.windowID==CGWindowID(window.windowNumber)}) else{return nil}
  let f=SCContentFilter(desktopIndependentWindow:me);camera=f;return f
 }
 /// Hands the picture over on whatever thread it arrives.
 private func shoot(_ then:@escaping(CGImage?)->Void){
  guard #available(macOS 14.4,*),let window else{then(nil);return}
  let size=window.frame.size,scale=window.screen?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
  let known=camera as? SCContentFilter
  Task.detached(priority:.userInitiated){
   var filter=known;if filter==nil{filter=await self.find()}
   guard let f=filter else{then(nil);return}
   let c=SCStreamConfiguration();c.width=Int(size.width*scale);c.height=Int(size.height*scale);c.showsCursor=false;c.ignoreShadowsSingleWindow=true
   then(try? await SCScreenshotManager.captureImage(contentFilter:f,configuration:c))
  }
 }
 /// Photographs the window as it is, then sets off and lets macOS begin.
 func prepare(_ go:@escaping()->Void){
  guard !busy else{return}
  if Desk.shared.topic != nil{Desk.shared.leave();DispatchQueue.main.asyncAfter(deadline:.now()+0.05){self.prepare(go)};return} // the choice is not in the picture
  let entering=window?.styleMask.contains(.fullScreen)==false
  guard let window,let screen=window.screen,window.isVisible,!window.isMiniaturized,!NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,entering || home != nil else{go();return}
  busy=true;arrived=false;flown=false;extras=outside?() ?? Extras();var asked=false
  shoot{image in DispatchQueue.main.async{
   guard !asked else{return}
   asked=true
   guard let image else{self.busy=false;go();return}
   self.paint()
   let shot=Shot(image:image,scene:Scene(frame:window.frame,parts:Parts.now)),s=Stage(screen);s.cover(shot);self.stage=s;self.first=shot
   func begin(){
    guard self.stage===s else{return}
    self.waiting=true;s.alive=true;go()
    // should macOS refuse, put everything back
    DispatchQueue.main.asyncAfter(deadline:.now()+1){[weak s] in if let s,self.stage===s,self.waiting{self.fail()}}
   }
   guard entering else{begin();return}
   let whole=Flight.whole(screen);self.home=window.frame
   window.alphaValue=0;NotificationCenter.default.post(name:.willWiden,object:window)
   self.arrange(whole.size,screen,s){
    let wide=Scene(frame:whole,parts:Parts.now)
    guard let looks=self.looks,shot.scene.complete,wide.complete else{self.fail();go();return}
    s.fly(image,small:shot.scene,wide:wide,expanding:true,looks,self.extras){self.flown=true;self.land()}
    self.photograph(s,begin)
   }
  }}
  DispatchQueue.main.asyncAfter(deadline:.now()+0.3){if !asked{asked=true;self.busy=false;go()}}
 }
 /// macOS changes the space now; the window has its new size already.
 func enter(){
  guard waiting,let window,let stage,let screen=NSScreen.screens.first(where:{$0.frame==stage.place}) ?? window.screen else{return}
  waiting=false;window.alphaValue=0
  window.styleMask.insert(.fullScreen);window.setFrame(Flight.whole(screen),display:true);window.free=false
 }
 func exit(){
  guard let window,let home=home.map(Flight.reachable) else{return}
  self.home=home
  guard waiting,let first,let stage else{window.styleMask.remove(.fullScreen);window.setFrame(home,display:true);self.home=nil;return}
  waiting=false;window.alphaValue=0
  window.styleMask.remove(.fullScreen)
  arrange(home.size,NSScreen.screens.first{$0.frame==stage.place},stage){
   let small=Scene(frame:home,parts:Parts.now)
   guard let looks=self.looks,small.complete,first.scene.complete else{self.flown=true;return}
   stage.fly(first.image,small:small,wide:first.scene,expanding:false,looks,self.extras){self.flown=true;self.land()}
   stage.alive=true
   // whatever SwiftUI still wants to draw: not before the picture is taken
   let taken=DispatchSemaphore(value:0);self.photograph(stage,taken:{taken.signal()}){};stage.hold(until:{taken.wait(timeout:.now()) == .success},atMost:0.15)
  }
 }
 /// macOS is done with the space.
 func arrive(){
  guard busy else{
   // it left without its pictures, as when another space was on show: the window still belongs where it was
   if let window,!window.styleMask.contains(.fullScreen),let home{window.free=false;window.setFrame(Flight.reachable(home),display:true);self.home=nil}
   return
  }
  arrived=true;stage?.alive=false;land()
 }
 /// Gives the window its new size where nobody sees it. Not invisible, that would give an empty picture.
 private func arrange(_ size:CGSize,_ screen:NSScreen?,_ stage:Stage,_ then:@escaping()->Void){
  guard let window else{return}
  window.free=true;window.setFrame(Flight.corner(size,screen),display:true)
  window.contentView?.layoutSubtreeIfNeeded();window.alphaValue=1
  DispatchQueue.main.async{
   guard self.stage===stage else{return}
   window.contentView?.layoutSubtreeIfNeeded();CATransaction.flush();then()
  }
 }
 private func photograph(_ stage:Stage,taken:@escaping()->Void={},_ then:@escaping()->Void){
  var gone=false;func go(){if !gone{gone=true;then()}}
  shoot{image in taken();if let image{stage.join(image)};DispatchQueue.main.async(execute:go)}
  DispatchQueue.main.asyncAfter(deadline:.now()+0.4,execute:go)
 }
 /// Both are done, the movement and macOS: the real window takes over under the last picture.
 private func land(){
  guard arrived,flown,let window else{return}
  if let home,!window.styleMask.contains(.fullScreen){
   window.free=false;if window.frame != home{window.setFrame(home,display:true)};window.contentView?.layoutSubtreeIfNeeded();self.home=nil
  }
  end()
 }
 /// The small window may have lain on a display that is gone.
 private static func reachable(_ r:CGRect)->CGRect{
  guard !NSScreen.screens.contains(where:{let i=$0.visibleFrame.intersection(r);return i.width>=80&&i.height>=80}),let v=NSScreen.main?.visibleFrame else{return r}
  let size=CGSize(width:min(r.width,v.width),height:min(r.height,v.height));return CGRect(x:v.midX-size.width/2,y:v.midY-size.height/2,width:size.width,height:size.height)
 }
 /// macOS gave up on the way: show the window again as it was, whatever has happened so far.
 func fail(){
  guard let window else{return}
  window.free=false
  if !window.styleMask.contains(.fullScreen),let home{window.setFrame(home,display:true);self.home=nil;NotificationCenter.default.post(name:.staysSmall,object:window)}
  else if let screen=window.screen,window.styleMask.contains(.fullScreen){window.setFrame(Flight.whole(screen),display:true)}
  end();window.alphaValue=1;busy=false
 }
 private func end(){
  guard let stage else{return}
  self.stage=nil;first=nil;waiting=false
  window?.alphaValue=1;CATransaction.flush()
  DispatchQueue.main.asyncAfter(deadline:.now()+0.03){stage.leave();self.busy=false;let then=self.landed;self.landed=nil;then?()}
 }
}
