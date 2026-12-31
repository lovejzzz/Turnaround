import AppKit
import Metal
import simd
import SwiftUI

// The media are photographs of things that were modelled and lit by a path tracer. Each photograph is kept in three parts: the
// thing itself, the light its label would send back if the label were white, and its outline. So any cover can be put on it
// while the song plays, and it lies in the same light as everything else. What turns or gives way with the song has many
// photographs, and the place in the song says which one is seen.

/// One of the 36 looks: three for every medium.
struct Look:Hashable{
 enum Way{case still,arm,deck,disc,pack,hubs,lights,juke} // what moves: nothing, an arm, a record under an arm, the thing itself, tape between reels, tape and hubs, a lamp, a whole machine
 let id:Int,name:String,way:Way
 /// Whether the cover turns with the record.
 var turns=false
 var round=false
 /// The part that turns, in the measures of the photograph: its middle and its radius.
 var middle=SIMD2<Float>(0,0),reach:Float=1.2
 /// It is wider than the others, for the arm or the box it comes with.
 var wide:Bool{id==2 || id==8 || id==29}
 static func ==(a:Look,b:Look)->Bool{a.id==b.id}
 func hash(into h:inout Hasher){h.combine(id)}
 static let all:[[Look]]=[
  [Look(id:0,name:"Two-Tone",way:.disc,turns:true,round:true),Look(id:2,name:"Smoke",way:.deck,turns:true),Look(id:1,name:"Splatter",way:.disc,turns:true,round:true)],
  [Look(id:3,name:"Turquoise",way:.disc,turns:true,round:true,reach:0.54),Look(id:4,name:"Red Vinyl",way:.still,turns:true,round:true),Look(id:5,name:"Steel Adapter",way:.still,turns:true,round:true)],
  [Look(id:6,name:"Oxblood",way:.disc,turns:true,round:true),Look(id:7,name:"Tortoiseshell",way:.disc,turns:true,round:true),Look(id:8,name:"Gramophone",way:.arm,turns:true)],
  [Look(id:9,name:"Aluminium",way:.pack,turns:true,round:true),Look(id:10,name:"Smoke",way:.pack,turns:true,round:true),Look(id:11,name:"Gold Master",way:.pack,turns:true,round:true)],
  [Look(id:12,name:"Clear",way:.hubs),Look(id:13,name:"Metal Frame",way:.hubs),Look(id:14,name:"Paper Label",way:.hubs)],
  [Look(id:15,name:"Ice Blue",way:.still,turns:true),Look(id:16,name:"Aluminium",way:.still,turns:true),Look(id:17,name:"Gold",way:.still,turns:true)],
  [Look(id:18,name:"Silver",way:.still,turns:true,round:true),Look(id:20,name:"Printed",way:.still,turns:true,round:true),Look(id:19,name:"Gold",way:.still,turns:true,round:true)],
  [Look(id:27,name:"Steel",way:.disc,turns:true,round:true),Look(id:29,name:"Blue Steel",way:.disc,turns:true,middle:SIMD2(-0.06,0),reach:0.93),Look(id:28,name:"Brass",way:.disc,turns:true,round:true)],
  [Look(id:30,name:"Studio",way:.lights),Look(id:31,name:"Smoke",way:.still),Look(id:32,name:"Stripes",way:.disc,middle:SIMD2(0.30,-0.33),reach:0.222)],
  [Look(id:45,name:"Handheld Grey",way:.still),Look(id:46,name:"Clear Purple",way:.still),Look(id:47,name:"Black & Gold",way:.still)],
  [Look(id:51,name:"3.5-inch",way:.still),Look(id:52,name:"Clear",way:.still),Look(id:53,name:"5.25-inch",way:.still)],
  [Look(id:101,name:"1946 Arch",way:.juke,turns:true),Look(id:102,name:"Fifties Carriage",way:.juke,turns:true),Look(id:103,name:"Sixties Wheel",way:.juke,turns:true)]
 ]
}

/// What a jukebox is doing: which of its two records is moved, and the photograph of it.
struct Scene36:Equatable{
 static let out=96,play=48 // photographs of a record that comes out, and of the needle on its way through the song
 var slot=0
 var frame:Float=Float(Scene36.out)
 static func at(_ p:Double,slot:Int)->Scene36{Scene36(slot:slot,frame:Float(out)+Float(min(1,max(0,p)))*Float(play-1))}
}

/// The photographs of one look, in one file: those of the front, on which it plays, or those of its way round to the side.
final class Pack{
 struct Group:Decodable{let from:Int,count:Int,w:Int,h:Int,crop:[Float]}
 struct Head:Decodable{let mode:Int,groups:[Group],fits:[[Float]],frames:[[Int]],two:Bool,poses:[[Float]]?,grain:Float} // of a photograph: where, how long, and the one it is told from
 let head:Head
 private let data:Data,start:Int,device:MTLDevice
 private struct Print:Hashable{let i:Int,small:Bool}
 private var kept=[Print:MTLTexture](),order=[Print](),asked=Set<Print>()
 private let lock=NSLock()
 private init?(_ name:String,_ device:MTLDevice){
  guard let url=Bundle.main.url(forResource:name,withExtension:"pack",subdirectory:"media"),let d=try? Data(contentsOf:url,options:.mappedIfSafe),d.count>4 else{return nil}
  let n=d.withUnsafeBytes{Int($0.loadUnaligned(as:UInt32.self))}
  guard d.count>4+n,let h=try? JSONDecoder().decode(Head.self,from:d.subdata(in:4..<4+n)) else{return nil}
  head=h;data=d;start=4+n;self.device=device
 }
 private static var open=[String:Pack]()
 private static let door=NSLock()
 static func of(_ look:Look,turned:Bool=false,_ device:MTLDevice)->Pack?{
  named((turned ? "t":"")+String(look.id),device)
 }
 static func named(_ name:String,_ device:MTLDevice)->Pack?{
  door.lock();defer{door.unlock()}
  if let p=open[name]{return p}
  let p=Pack(name,device);open[name]=p;return p
 }
 func group(_ i:Int)->Group{head.groups.last{$0.from<=i} ?? head.groups[0]}
 /// How many photographs stay in memory: all of what turns, a few of what is only passed through.
 private func room(_ small:Bool)->Int{head.mode==1 ? 24:small ? 100:52}
 private var keys=[(Int,MTLBuffer)]() // the last ones others were told from
 private func bytes<T>(_ i:Int,_ go:(UnsafeRawBufferPointer)->T)->T{let f=head.frames[i];return data.withUnsafeBytes{go(UnsafeRawBufferPointer(rebasing:$0[start+f[0]..<start+f[0]+f[1]]))}}
 /// The photograph, made smaller if it is seen small: one third is enough in the display.
 func develop(_ i:Int,_ scale:CGFloat=1)->MTLTexture?{
  guard let press=GrainPress.on(device) else{return nil}
  let g=group(i),p=Grain.Plan(g.w,g.h),k=head.frames[i][2];var key:MTLBuffer?
  if k>=0{
   lock.lock();key=keys.first{$0.0==k}?.1;lock.unlock()
   if key==nil{
    key=bytes(k){press.numbers($0,p,nil)};guard let key else{return nil}
    lock.lock();if !keys.contains(where:{$0.0==k}){keys.append((k,key));if keys.count>4{keys.removeFirst()}};lock.unlock()
   }
  }
  return bytes(i){press.develop($0,p,head.grain,scale,key)}
 }
 private func size(_ small:Bool)->CGFloat{head.mode==1 ? (small ? 0.5:1):small ? 1.0/3:0.75}
 private func keep(_ i:Print,_ t:MTLTexture){
  lock.lock();defer{lock.unlock()}
  asked.remove(i);if kept[i]==nil{order.append(i)};kept[i]=t
  while order.filter({$0.small==i.small}).count>room(i.small),let k=order.firstIndex(where:{$0.small==i.small}){kept[order.remove(at:k)]=nil}
 }
 subscript(_ n:Int,_ small:Bool)->MTLTexture?{
  let i=Print(i:min(max(0,n),head.frames.count-1),small:small)
  lock.lock();let t=kept[i];if t != nil,let k=order.firstIndex(of:i){order.remove(at:k);order.append(i)};lock.unlock()
  if let t{return t}
  if !small,Thread.isMainThread{ahead([i.i],false);return self[n,true]} // nobody waits for a large one: the small one stands in for it
  guard let t=develop(i.i,size(small)) else{return nil}
  keep(i,t);return t
 }
 /// Gets the next ones ready beside the main thread.
 func ahead(_ all:[Int],_ small:Bool){
  lock.lock();let new=all.filter{head.frames.indices.contains($0)}.map{Print(i:$0,small:small)}.filter{kept[$0]==nil && !asked.contains($0)};asked.formUnion(new);lock.unlock()
  guard !new.isEmpty else{return}
  DispatchQueue.global(qos:.userInitiated).async{DispatchQueue.concurrentPerform(iterations:new.count){k in autoreleasepool{if let t=self.develop(new[k].i,self.size(small)){self.keep(new[k],t)}}}}
 }
 /// Lets go of the photographs of everything that is not to be seen now.
 static func clear(but look:Look){
  door.lock();let all=open;door.unlock()
  for (k,p) in all where k != String(look.id){p.lock.lock();p.kept=[:];p.order=[];p.keys=[];p.lock.unlock()}
 }
 /// The large ones are needed only as long as one chooses.
 static func clearLarge(){
  door.lock();let all=open.values;door.unlock()
  for p in all{p.lock.lock();p.order.removeAll{!$0.small};p.kept=p.kept.filter{$0.key.small};p.lock.unlock()}
 }
}

/// Puts the cover on a medium.
final class Press{
 static let shared=Press()
 /// The one that works beside the main thread, for what is about to be seen.
 static let aside=Press()
 private let device:MTLDevice,queue:MTLCommandQueue,pipe:MTLComputePipelineState,plain:MTLComputePipelineState,hang:MTLComputePipelineState,flat:MTLSamplerState,deep:MTLSamplerState
 private init?(){
  guard let d=MTLCreateSystemDefaultDevice(),let q=GrainPress.on(d)?.queue,let l=try? d.makeLibrary(source:Press.source,options:nil),let f=l.makeFunction(name:"press"),let p=try? d.makeComputePipelineState(function:f),let g=l.makeFunction(name:"plate"),let o=try? d.makeComputePipelineState(function:g) else{return nil}
  guard let h=l.makeFunction(name:"hang"),let y=try? d.makeComputePipelineState(function:h) else{return nil}
  device=d;queue=q;pipe=p;plain=o;hang=y
  let s=MTLSamplerDescriptor();s.minFilter = .linear;s.magFilter = .linear;s.sAddressMode = .clampToEdge;s.tAddressMode = .clampToEdge;flat=d.makeSamplerState(descriptor:s)!
  s.mipFilter = .linear;s.maxAnisotropy=8;deep=d.makeSamplerState(descriptor:s)!
 }
 // MARK: covers
 private let book=NSLock() // at the start the first picture is made beside the main thread
 private static let easel=NSLock() // two may want the same cover
 private var covers=[(key:String,texture:MTLTexture,of:NSImage?)]() // the images are kept, for the key is their address
 private func texture(_ w:Int,_ h:Int,_ draw:(CGContext)->Void)->MTLTexture?{
  guard let c=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return nil}
  c.interpolationQuality = .high;draw(c)
  let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm_srgb,width:w,height:h,mipmapped:true);d.usage=[.shaderRead];d.storageMode = .shared
  guard let t=device.makeTexture(descriptor:d) else{return nil}
  withExtendedLifetime(c){t.replace(region:MTLRegionMake2D(0,0,w,h),mipmapLevel:0,withBytes:c.data!,bytesPerRow:w*4)}
  if let b=queue.makeCommandBuffer(),let e=b.makeBlitCommandEncoder(){e.generateMipmaps(for:t);e.endEncoding();b.commit()}
  return t
 }
 private static func paint(_ image:NSImage?,_ r:CGRect,_ c:CGContext){
  c.saveGState();c.clip(to:r);defer{c.restoreGState()}
  if let im=image?.cgImage(forProposedRect:nil,context:nil,hints:nil){
   let k=max(r.width/CGFloat(im.width),r.height/CGFloat(im.height)),w=CGFloat(im.width)*k,h=CGFloat(im.height)*k
   c.draw(im,in:CGRect(x:r.midX-w/2,y:r.midY-h/2,width:w,height:h));return
  }
  c.setFillColor(CGColor(srgbRed:0.694,green:0.231,blue:0.133,alpha:1));c.fill(r)
  let old=NSGraphicsContext.current;NSGraphicsContext.current=NSGraphicsContext(cgContext:c,flipped:false);defer{NSGraphicsContext.current=old}
  if let s=NSImage(systemSymbolName:"music.note",accessibilityDescription:nil)?.withSymbolConfiguration(.init(pointSize:r.height*0.34,weight:.black).applying(.init(paletteColors:[NSColor(ivory)]))){s.draw(in:CGRect(x:r.midX-s.size.width/2,y:r.midY-s.size.height/2,width:s.size.width,height:s.size.height))}
 }
 private func cover(_ image:NSImage?)->MTLTexture?{
  let key=image.map{String(UInt(bitPattern:ObjectIdentifier($0).hashValue))} ?? "none"
  book.lock();if let i=covers.firstIndex(where:{$0.key==key}){let e=covers.remove(at:i);covers.append(e);book.unlock();return e.texture};book.unlock()
  let made=texture(512,512){Press.easel.lock();Press.paint(image,CGRect(x:0,y:0,width:512,height:512),$0);Press.easel.unlock()}
  if let made{book.lock();covers.append((key,made,image));if covers.count>8{covers.removeFirst()};book.unlock()}
  return made
 }
 // MARK: the picture
 struct Shot{
  let look:Look,cover:NSImage?
  var before:NSImage?=nil,fade:Float=1 // the cover that is just going
  var played=0.0,angle=0.0
  var scene:Scene36?=nil
  var pixels:Int // how high
 }
 private var made=[(key:String,image:CGImage,of:[NSImage?])]()
 /// How far the photograph reaches: 1 is the edge of the medium.
 func box(_ look:Look)->[Float]{Pack.of(look,device)?.head.groups[0].crop ?? [-1,-1,1,1]}
 /// How many pixels of the photographs there are to be; the display takes the small ones.
 private func small(_ look:Look,_ pixels:Int)->Bool{let c=box(look);return look.way == .juke ? pixels<350:Float(pixels)/(c[3]-c[1])<140}
 private var frames:[Look.Way]{[.disc,.deck,.pack,.hubs]}
 func ready(_ look:Look,large:Bool=false){
  if !large,!Desk.shared.open{Pack.clear(but:look)} // while one chooses, those beside it stay ready
  guard frames.contains(look.way),let p=Pack.of(look,device) else{return}
  switch look.way{
  case .hubs:p.ahead(Array(48..<96),!large)
  case .deck:p.ahead(Array(0..<p.head.groups[0].count),!large)
  default:p.ahead(Array(stride(from:0,to:p.head.frames.count,by:large ? stepping(p,look):1)),!large)
  }
 }
 /// The large photographs of a thing that turns are taken half as often.
 private func stepping(_ p:Pack,_ look:Look)->Int{look.way == .pack || (look.way == .disc && p.head.groups[0].count>=48) ? 2:1}
 /// One photograph with the cover on it. The numbers say where each part of it is.
 private func develop(_ P:[Float],_ t:[MTLTexture?],_ art:MTLTexture,_ gone:MTLTexture)->CGImage?{
  draw(Int(P[0]),Int(P[1])){lay($0,P,t,art,gone)}
 }
 private func lay(_ e:MTLComputeCommandEncoder,_ P:[Float],_ t:[MTLTexture?],_ art:MTLTexture,_ gone:MTLTexture){
  e.setComputePipelineState(pipe);for i in 0..<4{e.setTexture(t[i] ?? t[0],index:i)}
  e.setTexture(art,index:4);e.setTexture(gone,index:5);e.setSamplerState(flat,index:0);e.setSamplerState(deep,index:1)
  e.setBytes(P,length:P.count*4,index:0)
 }
 /// A photograph that has no cover on it, as it is: a panel or a case. Its place is in mm around its middle, y down.
 func plate(_ name:String,_ i:Int)->Plates.Print?{
  guard let p=Pack.named(name,device),p.head.frames.indices.contains(i),let t=p.develop(i) else{return nil}
  let g=p.group(i);var w=UInt32(g.w)
  guard let im=draw(g.w,g.h,{e in e.setComputePipelineState(plain);e.setTexture(t,index:0);e.setBytes(&w,length:4,index:0)}) else{return nil}
  return .init(image:im,crop:CGRect(x:CGFloat(g.crop[0]),y:CGFloat(g.crop[1]),width:CGFloat(g.crop[2]-g.crop[0]),height:CGFloat(g.crop[3]-g.crop[1])))
 }
 private func draw(_ W:Int,_ H:Int,_ set:(MTLComputeCommandEncoder)->Void)->CGImage?{
  let bytes=W*4
  guard let out=device.makeBuffer(length:bytes*H,options:.storageModeShared),let b=queue.makeCommandBuffer(),let e=b.makeComputeCommandEncoder() else{return nil}
  set(e);e.setBuffer(out,offset:0,index:1)
  e.dispatchThreads(MTLSize(width:W,height:H,depth:1),threadsPerThreadgroup:MTLSize(width:8,height:8,depth:1));e.endEncoding();b.commit();b.waitUntilCompleted()
  guard b.error==nil,let from=CGDataProvider(data:withExtendedLifetime(out){Data(bytes:out.contents(),count:bytes*H)} as CFData) else{return nil}
  return CGImage(width:W,height:H,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:bytes,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),provider:from,decode:nil,shouldInterpolate:true,intent:.defaultIntent)
 }
 private func plan(_ W:Int,_ H:Int,_ g:Pack.Group,_ h:Pack.Head,_ fit:Int)->[Float]{
  var P=[Float](repeating:0,count:80)
  P[0]=Float(W);P[1]=Float(H);for i in 0..<4{P[2+i]=g.crop[i];P[24+i]=g.crop[i]};P[6]=Float(g.w);P[7]=Float(g.h);P[28]=P[6];P[29]=P[7];P[30]=1
  if h.fits.indices.contains(fit){for i in 0..<19{P[60+i]=h.fits[fit][i]};P[17]=h.two ? 1:0}
  return P
 }
 /// The medium on its way to the side: `n` from 0, the left side, over 11, the front, to 22, the right side.
 func turned(_ looks:[(Look,Int)],_ image:NSImage?,_ done:@escaping(Look,Int,CGImage)->Void){
  guard let art=cover(image) else{return}
  for (l,n) in looks where n==11{autoreleasepool{let c=box(l);if let im=self.image(.init(look:l,cover:image,played:0.3,pixels:Int(240*(c[3]-c[1])))){done(l,n,im)}}}
  let side=looks.filter{$0.1 != 11}
  DispatchQueue.concurrentPerform(iterations:side.count){k in autoreleasepool{
   let (l,n)=side[k];guard let p=Pack.of(l,turned:true,device) else{return}
   let i=n<11 ? n:n-1,g=p.head.groups[0];guard i<p.head.frames.count,let t=p.develop(i) else{return}
   var P=plan(g.w,g.h,g,p.head,i)
   if p.head.mode==1,let q=p.head.poses{P[8]=4;for i_ in 0..<9{P[40+i_]=q[i][i_];P[49+i_]=q[i][i_]}}
   if let im=develop(P,[t,t,nil,nil],art,art){done(l,n,im)}
  }}
 }
 private func setting(_ s:Shot)->(key:String,P:[Float],t:[MTLTexture?])?{
  guard let pack=Pack.of(s.look,device) else{return nil}
  let h=pack.head,g=h.groups[0],crop=g.crop,H=max(16,s.pixels),W=Int((Float(H)*(crop[2]-crop[0])/(crop[3]-crop[1])).rounded()),n=g.count,small=small(s.look,H)
  let p=Float(min(1,max(0,s.played.isFinite ? s.played:0))),deg=Float(s.angle.truncatingRemainder(dividingBy:360))
  var P=plan(W,H,g,h,0),t=[MTLTexture?](repeating:nil,count:4)
  var what="",angle=s.look.turns ? deg:0
  /// Two photographs of a thing that turns, and how far each has to be turned on. They were taken against the clock.
  func turn(_ count:Int,_ step:Float,_ a:Float,_ by:Int=1)->(Int,Int,Float,Float){
   let step=step*Float(by),all=count/by;var x=(-a).truncatingRemainder(dividingBy:Float(all)*step);if x<0{x+=Float(all)*step}
   let k=min(all-1,Int(x/step));return (k*by,(k+1)%all*by,x/step-Float(k),step * .pi/180)}
  func spin(_ w:Float,_ step:Float){P[9]=w;P[10]=w*step;P[11]=(w-1)*step}
  let by=small ? 1:stepping(pack,s.look)
  switch s.look.way{
  case .still:t[0]=pack[0,small];t[1]=t[0]
  case .lights:let k=min(n-1,Int(p*Float(n)));t[0]=pack[k,small];t[1]=t[0];what="\(k)"
  case .arm:let x=p*Float(n-1),k=min(n-2,Int(x));t[0]=pack[k,small];t[1]=pack[k+1,small];P[9]=x-Float(k);what="\(k) \(Int(P[9]*64))"
  case .deck: // the record turns, the arm over it goes with the song
   let (a,b,w,step)=turn(n,360/Float(n),deg),x=p*Float(h.groups[1].count-1),k=min(h.groups[1].count-2,Int(x));spin(w,step)
   P[8]=5;t[0]=pack[a,small];t[1]=pack[b,small];t[2]=pack[n+k,small];t[3]=pack[n+k+1,small];P[35]=x-Float(k);what="\(a) \(Int(w*128)) \(k) \(Int(P[35]*64))"
  case .disc:
   let own=s.look.id==32 ? Float((s.angle/4).truncatingRemainder(dividingBy:360)):deg,(a,b,w,step)=turn(n,n==16 ? 7.5:360/Float(n),own,by);spin(w,step)
   P[8]=1;t[0]=pack[a,small];t[1]=pack[b,small];t[2]=pack[0,small];P[34]=s.look.id==29 ? 1:0;what="\(a) \(Int(w*128))"
  case .pack:
   let (a,b,w,step)=turn(48,7.5,deg,by);spin(w,step);P[8]=3
   let R=Float(0.875*0.875)+(Float(0.425*0.425)-Float(0.875*0.875))*p
   t[0]=pack[a,small];t[1]=pack[b,small];t[2]=pack[48+a,small];t[3]=pack[48+b,small];P[33]=R.squareRoot();what="\(a) \(Int(w*128)) \(Int(P[33]*2000))"
  case .hubs:
   let x=p*47,k=min(46,Int(x)),(a,b,w,step)=turn(48,7.5,deg),hub=h.groups[1];spin(w,step);P[35]=w;P[9]=x-Float(k);P[8]=2
   t[0]=pack[k,small];t[1]=pack[k+1,small];t[2]=pack[48+a,small];t[3]=pack[48+b,small]
   for i in 0..<4{P[24+i]=hub.crop[i]};P[28]=Float(hub.w);P[29]=Float(hub.h);what="\(k) \(Int(P[9]*64)) \(a) \(Int(w*128))"
  case .juke:
   let sc=s.scene ?? .at(Double(p),slot:0),base=sc.slot*(Scene36.out+Scene36.play),f=min(Float(Scene36.out+Scene36.play-1),max(0,sc.frame)),k=Int(f),l=min(k+1,Scene36.out+Scene36.play-1)
   // a record on its way is shown photograph by photograph, the needle glides
   let mix:Float=k>=Scene36.out ? f-Float(k):0
   P[8]=4;t[0]=pack[base+k,small];t[1]=mix>0 ? pack[base+l,small]:t[0];P[9]=mix;what="\(base+k) \(Int(mix*64))"
   if let q=h.poses{for i in 0..<9{P[40+i]=q[base+k][i];P[49+i]=q[base+l][i]}}
   if k<Scene36.out{pack.ahead((1...8).map{base+min(k+$0,Scene36.out)},small)}
  }
  guard t[0] != nil,t[1] != nil else{return nil}
  if angle<0{angle+=360}
  let key="\(s.look.id) \(W) \(t.reduce(0){$0+($1?.height ?? 0)}) \(what) \(Int(angle*8)) \(s.cover.map{"\(ObjectIdentifier($0).hashValue)"} ?? "-") \(s.fade<1 ? "\(Int(s.fade*60)) \(s.before.map{"\(ObjectIdentifier($0).hashValue)"} ?? "-")":"")"
  P[12]=s.look.middle.x;P[13]=s.look.middle.y;P[14]=s.look.reach;P[15]=angle * .pi/180;P[30]=s.fade
  return (key,P,t)
 }
 private func covers(_ s:Shot)->(MTLTexture,MTLTexture)?{
  guard let art=cover(s.cover),let gone=s.fade<1 ? cover(s.before):art else{return nil}
  return (art,gone)
 }
 func image(_ s:Shot)->CGImage?{
  guard let (key,P,t)=setting(s) else{return nil}
  book.lock();if let i=made.firstIndex(where:{$0.key==key}){let e=made.remove(at:i);made.append(e);book.unlock();return e.image};book.unlock()
  guard let (art,gone)=covers(s),let im=develop(P,t,art,gone) else{return nil}
  book.lock();made.append((key,im,[s.cover,s.fade<1 ? s.before:nil]));if made.count>24{made.removeFirst()};book.unlock()
  return im
 }
 /// Where the pictures of a medium that moves are made: in memory that the screen reads as it is, so that nothing has to be copied or
 /// converted forty times a second. While one is seen the next is made in another.
 final class Easel{
  fileprivate var key="",size=(0,0),all=[(IOSurface,MTLTexture)](),at=0,draft:MTLBuffer?
  fileprivate var kept:[NSImage?]=[] // the key has their address
 }
 /// The same photograph as `image`, on the easel. Nothing if it is there already.
 func paint(_ s:Shot,_ easel:Easel)->IOSurface?{
  guard let (key,P,t)=setting(s),key != easel.key,let (art,gone)=covers(s) else{return nil}
  let W=Int(P[0]),H=Int(P[1])
  if easel.size != (W,H){easel.size=(W,H);easel.all=[];easel.at=0;easel.draft=device.makeBuffer(length:W*H*4,options:.storageModePrivate)}
  var next=(0..<easel.all.count).map{(easel.at+1+$0)%easel.all.count}.first{$0 != easel.at && !easel.all[$0].0.isInUse}
  if next==nil,easel.all.count<5{
   guard let f=IOSurface(properties:[.width:W,.height:H,.bytesPerElement:4,.pixelFormat:0x42475241]) else{return nil} // BGRA
   if let c=CGColorSpace(name:CGColorSpace.sRGB)?.copyPropertyList(){IOSurfaceSetValue(f,kIOSurfaceColorSpace,c)}
   let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:W,height:H,mipmapped:false);d.usage=[.shaderWrite];d.storageMode = .shared
   guard let x=device.makeTexture(descriptor:d,iosurface:f,plane:0) else{return nil}
   easel.all.append((f,x));next=easel.all.count-1
  }
  guard let draft=easel.draft,let b=queue.makeCommandBuffer(),let e=b.makeComputeCommandEncoder() else{return nil}
  let n=next ?? (easel.at+1)%easel.all.count,group=MTLSize(width:8,height:8,depth:1),all=MTLSize(width:W,height:H,depth:1)
  lay(e,P,t,art,gone);e.setBuffer(draft,offset:0,index:1);e.dispatchThreads(all,threadsPerThreadgroup:group)
  var w=UInt32(W);e.setComputePipelineState(hang);e.setBytes(&w,length:4,index:0);e.setTexture(easel.all[n].1,index:0);e.dispatchThreads(all,threadsPerThreadgroup:group)
  e.endEncoding();b.commit();b.waitUntilCompleted()
  guard b.error==nil else{return nil}
  easel.at=n;easel.key=key;easel.kept=[s.cover,s.fade<1 ? s.before:nil];return easel.all[n].0
 }
 /// Where the cover lies on a medium, in parts of its photograph, counted from above.
 func place(_ look:Look)->CGRect?{
  guard let h=Pack.of(look,device)?.head,let c=h.groups.first?.crop else{return nil}
  func box(_ m:simd_float3x3,_ a:SIMD2<Float>,_ b:SIMD2<Float>)->CGRect{
   func at(_ p:SIMD2<Float>)->CGPoint{let v=m*SIMD3(p.x,p.y,1),X=v.x/v.z,Y=v.y/v.z;return CGPoint(x:CGFloat((X-c[0])/(c[2]-c[0])),y:CGFloat((c[3]-Y)/(c[3]-c[1])))}
   let a=at(a),b=at(b);return CGRect(x:min(a.x,b.x),y:min(a.y,b.y),width:abs(b.x-a.x),height:abs(b.y-a.y)).intersection(CGRect(x:0,y:0,width:1,height:1))
  }
  if h.mode==1{ // the pose takes the label to the picture; its inverse is kept
   guard let q=h.poses?[Scene36.out],q.count==9 else{return nil}
   return box(simd_float3x3(SIMD3(q[0],q[1],q[2]),SIMD3(q[3],q[4],q[5]),SIMD3(q[6],q[7],q[8])).inverse,SIMD2(-1,1),SIMD2(1,-1))
  }
  guard let f=h.fits.first,f.count>=8 else{return nil}
  let m=simd_float3x3(SIMD3(f[0],f[3],f[6]),SIMD3(f[1],f[4],f[7]),SIMD3(f[2],f[5],1));guard abs(m.determinant)>1e-6 else{return nil}
  return box(m.inverse,SIMD2(0,0),SIMD2(1,1))
 }
 private static let source="""
 #include <metal_stdlib>
 using namespace metal;
 static float tone(float x){float v=max(0.0,x*.80);return saturate((v*(2.51*v+.03))/(v*(2.43*v+.59)+.14));}
 static float3 gam(float3 x){return select(1.055*pow(max(x,1e-6),1/2.4)-.055,12.92*x,x<=.0031308);}
 static float3 ungam(float3 x){return select(pow((x+.055)/1.055,2.4),x/12.92,x<=.04045);}
 static float2 rot(float2 p,float a){float c=cos(a),s=sin(a);return float2(c*p.x-s*p.y,s*p.x+c*p.y);}
 struct F{float3 b,l;float a;};
 kernel void press(texture2d<float> t0 [[texture(0)]],texture2d<float> t1 [[texture(1)]],texture2d<float> t2 [[texture(2)]],texture2d<float> t3 [[texture(3)]],texture2d<float> art [[texture(4)]],texture2d<float> gone [[texture(5)]],
  sampler flat_ [[sampler(0)]],sampler deep [[sampler(1)]],constant float*P [[buffer(0)]],device uchar4*out [[buffer(1)]],uint2 id [[thread_position_in_grid]]){
  const float2 tile=float2(P[6],P[7]),size=float2(P[0],P[1]);const int mode=int(P[8]);const float n=3;
  const float2 lo=float2(P[2],P[3]),hi=float2(P[4],P[5]);
  const float2 lo2=float2(P[24],P[25]),hi2=float2(P[26],P[27]),tile2=float2(P[28],P[29]);
  auto tap=[&](texture2d<float> t,float2 q,float i,float2 tile){float k=float(t.get_height())/tile.y;q=clamp(q,float2(.5/k),tile-.5/k);return t.sample(flat_,float2((q.x+i*tile.x)/(n*tile.x),q.y/tile.y),level(0)).rgb;};
  auto part=[&](texture2d<float> t,float2 p,float2 lo,float2 hi,float2 tile){float2 q=float2((p.x-lo.x)/(hi.x-lo.x),(hi.y-p.y)/(hi.y-lo.y))*tile;F f;f.b=tap(t,q,0,tile);f.l=tap(t,q,1,tile);f.a=tap(t,q,2,tile).g;return f;};
  auto take=[&](texture2d<float> t,float2 p){return part(t,p,lo,hi,tile);};
  auto mixed=[&](F a,F b,float w){F f;f.b=mix(a.b,b.b,w);f.l=mix(a.l,b.l,w);f.a=mix(a.a,b.a,w);return f;};
  // the cover at one place; the two others say how far the next pixels are
  const float turn_c=cos(P[15]),turn_s=sin(P[15]);const float2 dot_=(hi-lo)/size*.6;
  auto about=[&](float2 d){return float2(turn_c*d.x+turn_s*d.y,-turn_s*d.x+turn_c*d.y);};
  auto label=[&](float2 uv,float2 ux,float2 uy){float2 x=about(ux-uv),y=about(uy-uv);uv=about(uv-.5)+.5;
   float3 c=art.sample(deep,uv,gradient2d(x,y)).rgb;if(P[30]<1)c=mix(gone.sample(deep,uv,gradient2d(x,y)).rgb,c,P[30]);return c;};
  auto fit=[&](float2 p){constant float*k=P+60+((P[17]>.5&&P[76]*p.x+P[77]*p.y+P[78]<=0)?8:0);return float2(k[0]*p.x+k[1]*p.y+k[2],k[3]*p.x+k[4]*p.y+k[5])/(k[6]*p.x+k[7]*p.y+1);};
  auto lay=[&](float2 p){return label(fit(p),fit(p+float2(dot_.x,0)),fit(p+float2(0,dot_.y)));};
  float4 sum=0;const int S=3;
  for(int j=0;j<S;j++)for(int i=0;i<S;i++){
   float2 e=(float2(id)+(float2(i,j)+.5)/float(S))/size;float2 p=float2(mix(lo.x,hi.x,e.x),mix(hi.y,lo.y,e.y));
   if(mode==4){
    float3 c=0;float a=0;
    for(int k=0;k<2;k++){float w=k==0?1-P[9]:P[9];if(w<=0)continue;constant float*m=P+40+k*9;texture2d<float> t=k==0?t0:t1;float2 q=e*tile;a+=w*tap(t,q,2,tile).g;
     auto on=[&](float2 p){float3 v=float3(m[0],m[1],m[2])*p.x+float3(m[3],m[4],m[5])*p.y+float3(m[6],m[7],m[8]);return float2(v.x/v.z*.5+.5,.5-v.y/v.z*.5);};
     c+=w*(tap(t,q,0,tile)+max(tap(t,q,1,tile)-.012,0.0)*gam(label(on(p),on(p+float2(dot_.x,0)),on(p+float2(0,dot_.y)))));}
    a=saturate(a*1.03-.015);sum+=float4(min(c,1.0)*a,a);continue;
   }
   F f;
   if(mode==0)f=mixed(take(t0,p),take(t1,p),P[9]);
   else if(mode==1||mode==3||mode==5){
    float2 c=float2(P[12],P[13]),d=p-c;float2 a=rot(d,-P[10])+c,b=rot(d,-P[11])+c;float w=P[9];
    // the arm that lies over the music box disc does not turn
    auto under=[&](float2 x){return P[34]>0&&BAR(x);};
    if(mode!=3&&(length(d)>P[14]||under(p)))f=take(mode==5?t0:t2,p);
    else{
     if(under(a))w=1;if(under(b))w=under(a)?w:0;
     if(mode!=3){f=under(a)&&under(b)?take(t2,p):mixed(take(t0,a),take(t1,b),w);}
     else{float k=smoothstep(-.006,.006,length(p)-P[33]);f=mixed(mixed(take(t0,a),take(t1,b),w),mixed(take(t2,a),take(t3,b),w),k);}
    }
   }else{
    f=mixed(take(t0,p),take(t1,p),P[9]);
    float2 c=float2(p.x<0?-.404:.404,-.024),d=p-c;float r=length(d);
    if(r<.150){F h=mixed(part(t2,rot(d,-P[10])+c,lo2,hi2,tile2),part(t3,rot(d,-P[11])+c,lo2,hi2,tile2),P[35]);f=mixed(h,f,smoothstep(.142,.150,r));}
   }
   float3 b=f.b*f.b,l=f.l*f.l;b=b/max(1-b,.004);l=l/max(1-l,.004);
   float3 v=b+l*lay(p);float all=f.a;
   if(mode==5){ // the arm, and the shade it throws on the record
    float2 q=float2((p.x-lo.x)/(hi.x-lo.x),(hi.y-p.y)/(hi.y-lo.y))*tile;
    auto open=[&](float3 x){x*=x;return x/max(1-x,.004);};
    float3 c=0,s=0,o=0;for(int k=0;k<2;k++){float w=k==0?1-P[35]:P[35];texture2d<float> t=k==0?t2:t3;float3 m=tap(t,q,2,tile);c+=w*m.r*open(tap(t,q,0,tile));s+=w*open(tap(t,q,1,tile)).g*2;o+=w*m;}
    v=v*s*(1-o.r)+c;all=max(all,o.g);
   }
   float m=max(max(v.x,v.y),max(v.z,1e-6)),t=tone(m)/m;float a=smoothstep(.02,.98,all);
   sum+=float4(gam(min(.55*float3(tone(v.x),tone(v.y),tone(v.z))+.45*v*t,1.0))*a,a);
  }
  sum/=float(S*S);out[id.y*uint(P[0])+id.x]=uchar4(saturate(sum)*255+.5);
 }
 kernel void hang(texture2d<float,access::write> t [[texture(0)]],constant uint&w [[buffer(0)]],device const uchar4*from [[buffer(1)]],uint2 id [[thread_position_in_grid]]){
  t.write(float4(from[id.y*w+id.x])/255,id);
 }
 kernel void plate(texture2d<float> t [[texture(0)]],constant uint&w [[buffer(0)]],device uchar4*out [[buffer(1)]],uint2 id [[thread_position_in_grid]]){
  float a=smoothstep(.015,.985,t.read(uint2(id.x+2*w,id.y)).g);float3 c=min(t.read(id).rgb,a);out[id.y*w+id.x]=uchar4(float4(c,a)*255+.5);
 }
 """.replacingOccurrences(of:"BAR(x)",with:"((x.x>-.06&&x.y<.080&&x.y>-.150)||length(x+float2(.06,0))<.118)")
}
