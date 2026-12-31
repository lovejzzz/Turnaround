import SwiftUI

/// A list of songs, by the names the library knows them by.
struct Playlist:Codable,Identifiable,Equatable{
 static let all="all",stars="favorites"
 var id=UUID().uuidString
 var name:String
 var songs=[String]()
 /// For a list that came from a link: the link, its songs in their order there, and which file is which of them.
 var link:String?,order:[String]?,origin:[String:String]?
 var picture:String?
 /// Everything, the newest first. It is always there.
 var fixed:Bool{id==Playlist.all}
 var takes:Bool{!fixed} // songs can be put in by hand
 var icon:String{id==Playlist.all ? "square.stack":id==Playlist.stars ? "star":"music.note"}
 /// Songs from the link lie as they do there; what was put in by hand comes after them.
 mutating func add(_ song:String,as code:String?=nil){
  if let code{var o=origin ?? [:];o[song]=code;origin=o}
  if !songs.contains(song){songs.append(song)}
  guard let order,let origin else{return}
  let place=Dictionary(order.enumerated().map{($1,$0)},uniquingKeysWith:{a,_ in a})
  songs=songs.enumerated().sorted{a,b in
   let x=origin[a.element].flatMap{place[$0]} ?? Int.max,y=origin[b.element].flatMap{place[$0]} ?? Int.max
   return x==y ? a.offset<b.offset:x<y
  }.map(\.element)
 }
}
/// What a link with many songs behind it leaves in the library.
struct Batch{let id=UUID().uuidString;let name:String,link:String,picture:String?,order:[String],have:[String:String]} // have: code and file of those that are there already

final class Playlists:ObservableObject{
 static let shared=Playlists()
 private static let key="playlists",starKey="goldStars"
 @Published private(set) var lists:[Playlist]
 @Published var current=Playlist.all
 private var begun=[String:String]() // a batch, and the list it goes to
 init(){
  let d=UserDefaults.standard
  if let data=d.data(forKey:Playlists.key),let all=try? JSONDecoder().decode([Playlist].self,from:data),all.contains(where:{$0.id==Playlist.all}){lists=all.filter{$0.id != "recent" && !($0.id==Playlist.stars && $0.songs.isEmpty)};return} // a trial of 1.72 had one more
  lists=[Playlist(id:Playlist.all,name:"All Songs")]
  let stars=d.stringArray(forKey:Playlists.starKey) ?? []
  if !stars.isEmpty{lists.append(Playlist(id:Playlist.stars,name:"Favorites",songs:stars.sorted()))}
 }
 private func save(){
  let d=UserDefaults.standard
  if let data=try? JSONEncoder().encode(lists){d.set(data,forKey:Playlists.key)}
  d.set(self[Playlist.stars]?.songs ?? [],forKey:Playlists.starKey)
 }
 private func at(_ id:String)->Int?{lists.firstIndex{$0.id==id}}
 subscript(_ id:String)->Playlist?{lists.first{$0.id==id}}
 var now:Playlist{self[current] ?? lists[0]}
 private func change(_ id:String,_ act:(inout Playlist)->Void){
  guard let i=at(id) else{return}
  var l=lists[i];act(&l);if l != lists[i]{lists[i]=l;save()}
 }
 func add(_ song:String,to id:String){if self[id]?.takes==true{change(id){$0.add(song)}}}
 func take(_ song:String,from id:String){change(id){l in l.songs.removeAll{$0==song};l.origin?[song]=nil}
  if id==Playlist.stars,self[id]?.songs.isEmpty==true{delete(id)} // it comes back with the next star
 }
 /// The song is not in the library any more.
 func forget(_ song:String){for l in lists{take(song,from:l.id)}}
 // MARK: stars
 func starred(_ song:String)->Bool{self[Playlist.stars]?.songs.contains(song)==true}
 func star(_ song:String){
  if starred(song){take(song,from:Playlist.stars);return}
  if at(Playlist.stars)==nil{ // the first star makes the list, right after the one that is always there
   lists.insert(Playlist(id:Playlist.stars,name:"Favorites"),at:lists.prefix(while:\.fixed).count)
  }
  add(song,to:Playlist.stars)
 }
 // MARK: the lists themselves
 func make()->String{
  let taken=Set(lists.map(\.name)),name=taken.contains("New Playlist") ? "New Playlist \((2...).first{!taken.contains("New Playlist \($0)")}!)":"New Playlist"
  let l=Playlist(name:name);lists.append(l);save();return l.id
 }
 func rename(_ id:String,_ name:String){
  let name=name.trimmingCharacters(in:.whitespacesAndNewlines);if !name.isEmpty{change(id){$0.name=name}}
 }
 func delete(_ id:String){
  guard let i=at(id),!lists[i].fixed else{return}
  if let p=lists[i].picture{try? fm.removeItem(atPath:p)}
  lists.remove(at:i);if current==id{current=Playlist.all};save()
 }
 func move(_ id:String,to b:Int,saving:Bool=true){
  guard let a=at(id),lists.indices.contains(b),a != b else{return}
  let l=lists.remove(at:a);lists.insert(l,at:b);if saving{save()}
 }
 func settle(){save()}
 // MARK: from a link
 /// Whether a list for this link is there already.
 func from(_ link:String)->Playlist?{lists.first{$0.link==link}}
 /// The list for these songs: the one from the last time, or a new one. It is shown at once, so that one sees them come in.
 func begin(_ b:Batch){
  if begun[b.id]==nil{
   if let old=from(b.link){begun[b.id]=old.id;change(old.id){$0.order=b.order}}
   else{let l=Playlist(name:b.name,link:b.link,order:b.order);lists.append(l);begun[b.id]=l.id}
   current=begun[b.id]!
   paint(b)
  }
  guard let id=begun[b.id] else{return}
  change(id){l in for code in b.order{if let song=b.have[code]{l.add(song,as:code)}}};save()
 }
 func arrive(_ song:String,as code:String,_ b:Batch){
  if begun[b.id]==nil{begin(b)}
  if let id=begun[b.id]{change(id){$0.add(song,as:code)}} // not if it was deleted meanwhile
 }
 private static let shelf=fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Turnaround/Playlists",isDirectory:true)
 private func paint(_ b:Batch){
  guard let id=begun[b.id],let text=b.picture,let url=URL(string:text),url.scheme=="https" else{return}
  Task{@MainActor in
   guard let (data,_)=try? await URLSession.shared.data(from:url),NSImage(data:data) != nil else{return}
   let file=Playlists.shelf.appendingPathComponent(id+"-"+String(b.id.prefix(6))+".img"),old=self[id]?.picture
   guard self[id] != nil,(try? fm.createDirectory(at:Playlists.shelf,withIntermediateDirectories:true)) != nil,(try? data.write(to:file)) != nil else{return}
   change(id){$0.picture=file.path};if let old,old != file.path{try? fm.removeItem(atPath:old)}
  }
 }
}

// MARK: the keys

/// The cap of a key, made of what the panels of the style are made of.
struct Cap{
 let id:Int
 /// The corners go with those of the tray around the keys, which are of 4.
 static let radius:CGFloat=2
 /// The edge, as wide above as below: up it catches the light, down it lies in the shade of the panel.
 static func edge(_ down:Bool)->LinearGradient{LinearGradient(colors:down ? [.black.opacity(0.85),.black.opacity(0.35),.white.opacity(0.22)]:[.white.opacity(0.55),.white.opacity(0.08),.black.opacity(0.42)],startPoint:.top,endPoint:.bottom)}
 let top:Int,low:Int,sheet:Bool // without the sheet it is moulded, from one colour into the other
 let plate:(Int,Int),ink:Int
 let trim:Int?,gloss:Double
 init(_ skin:Int){
  id=CaseStyle(skin).id
  func set(_ top:Int,_ low:Int,_ sheet:Bool,_ plate:(Int,Int),_ ink:Int,_ trim:Int?,_ gloss:Double)->(Int,Int,Bool,(Int,Int),Int,Int?,Double){(top,low,sheet,plate,ink,trim,gloss)}
  let v:(Int,Int,Bool,(Int,Int),Int,Int?,Double)
  switch id{
  case 1:v=set(0x2c808c,0x0b323a,false,(0x1e6470,0x0a2c33),0xffe4ad,nil,0.5)      // teal Bakelite
  case 6:v=set(0xa92535,0x43070f,false,(0x861a28,0x38060c),0xffe3c0,0xc99a4e,0.5)  // wine Bakelite, a brass line
  case 7:v=set(0x35507f,0x14223e,true,(0xc9d2de,0x8590a2),0x17233b,0xb9c6d8,0.25) // engraved enamel, a silver plate
  case 8:v=set(0x8a5227,0x40230f,true,(0xe3bd74,0x9b6f31),0x2c1808,nil,0.12)       // walnut, a brass plate
  case 9:v=set(0xfffaf0,0xe2d1b1,true,(0xfffaf0,0xe9dcc2),0x5b3517,0xc79b48,0.6)   // china with a gold line
  case 10:v=set(0x2a6552,0x0d2a22,true,(0x16382e,0x0a1c17),0xb9f7de,0xb08c4c,0.15) // green dial, brass, luminous writing
  case 11:v=set(0xdc6431,0xb5451d,false,(0xf6efe4,0xd9cdbc),0x2b1c12,nil,0.35)     // orange plastic, a white plate
  case 12:v=set(0x322d2e,0x171415,false,(0x2c2829,0x181516),0xffdc8c,nil,0.45)     // black lacquer mended with gold
  case 13:v=set(0xbfe6ea,0x6fa9b0,true,(0xc3e4e8,0x86b9bf),0x0f3038,nil,0.55)      // ice
  case 14:v=set(0x55524f,0x1f1d1c,true,(0x4a4744,0x1c1a19),0xffebca,nil,0.1)       // graphite with ribs
  case 15:v=set(0xa4583c,0x4a2013,true,(0xf7ecd3,0xd6c39c),0x3d1d10,0xe09a74,0.2)  // copper, an ivory plate as on the knob
  default:v=set(0xd6cbbd,0x8f8375,true,(0xcfc4b6,0x978b7d),0x241d17,nil,0.12)      // brushed titanium
  }
  (top,low,sheet,plate,ink,trim,gloss)=v
 }
 /// The material, with light from above.
 @ViewBuilder func body(_ dim:Double=0,_ key:String="")->some View{
  ZStack{
   if sheet{
    Stock.sheet(id).resizable(resizingMode:.tile).interpolation(.high)
    LinearGradient(colors:[.white.opacity(0.2),.white.opacity(0.03),.black.opacity(0.3)],startPoint:.top,endPoint:.bottom)
   }else{LinearGradient(colors:[Color(hex:top),Color(hex:low)],startPoint:.top,endPoint:.bottom)}
   if id==12{Mended(key:key)}
   // light from above and the left, soft and without a line anywhere
   LinearGradient(colors:[.white.opacity(gloss*0.3),.clear,.black.opacity(0.1)],startPoint:.topLeading,endPoint:.bottomTrailing)
   Color.black.opacity(dim)
  }
 }
}
/// Where the lacquer broke. No two keys broke alike, and each stays as it is.
private struct Mended:View{
 let key:String
 private static let ways:[[[(CGFloat,CGFloat)]]]=[
  [[(0.70,0),(0.74,0.13),(0.69,0.22),(0.80,0.36),(0.86,0.52),(1,0.60)],[(0.80,0.36),(0.90,0.31)]],
  [[(0,0.70),(0.10,0.64),(0.15,0.73),(0.24,0.80),(0.27,1)],[(0.15,0.73),(0.12,0.86)],[(1,0.12),(0.93,0.17),(0.90,0.10),(0.84,0)]],
  [[(0.16,0),(0.20,0.16),(0.13,0.29),(0.17,0.45),(0.10,0.62),(0.14,0.80),(0.08,1)],[(0.13,0.29),(0.05,0.34)]],
  [[(1,0.30),(0.90,0.36),(0.86,0.50),(0.90,0.66),(0.80,0.82),(0.82,1)],[(0.90,0.66),(1,0.74)]],
  [[(0.42,1),(0.35,0.90),(0.24,0.86),(0.13,0.74),(0,0.72)],[(0.24,0.86),(0.20,0.95)]]
 ]
 var body:some View{
  let n=Int(key.utf8.reduce(UInt32(2166136261)){($0^UInt32($1)) &* 16777619}>>9),flip=n/5%2==1
  Canvas{c,s in
   for (w,way) in Self.ways[n%5].enumerated(){
    let p=way.map{CGPoint(x:(flip ? 1-$0.0:$0.0)*s.width,y:$0.1*s.height)}
    var gold=Path(),light=Path()
    for i in 0..<(p.count-1){ // bent a little, and laid on by hand: here more of it, there less
     let a=p[max(0,i-1)],b=p[i],d=p[i+1],e=p[min(p.count-1,i+2)]
     for j in 0..<14{
      let t=CGFloat(j)/14,u=t*t,v=u*t
      func at(_ a:CGFloat,_ b:CGFloat,_ d:CGFloat,_ e:CGFloat)->CGFloat{let q=(2*b+(d-a)*t),r=(2*a-5*b+4*d-e)*u,z=(3*b-a-3*d+e)*v;return (q+r+z)/2}
      let x=at(a.x,b.x,d.x,e.x),y=at(a.y,b.y,d.y,e.y),k=CGFloat(i)+t,r=0.42+0.13*sin(k*2.3+CGFloat(n%7+w))+0.09*sin(k*5.9+1)
      gold.addEllipse(in:CGRect(x:x-r,y:y-r,width:2*r,height:2*r));light.addEllipse(in:CGRect(x:x-r*0.4-0.1,y:y-r*0.4-0.18,width:r*0.8,height:r*0.8))
     }
    }
    c.fill(gold,with:.color(Color(hex:0x7d5e30)));c.fill(light,with:.color(Color(hex:0xc9a45a).opacity(0.7)))
   }
  }
 }
}
/// The picture on a key: its own, or put together from the covers of its songs. Painted once.
enum Mosaic{
 private static let done:NSCache<NSString,NSImage>={let c=NSCache<NSString,NSImage>();c.countLimit=120;return c}()
 static func picture(_ list:Playlist,_ entries:[String:Entry],_ library:Library)->NSImage?{
  if let p=list.picture{
   if let ready=done.object(forKey:p as NSString){return ready}
   if let own=NSImage(contentsOfFile:p){done.setObject(own,forKey:p as NSString);return own}
  }
  var seen=Set<String>(),found=[Entry]()
  for s in list.songs{
   guard let e=entries[s],!e.cover.isEmpty,seen.insert(e.album+e.artist).inserted else{continue}
   found.append(e);if found.count==4{break}
  }
  if found.isEmpty{return nil}
  let key=found.map{$0.cover+$0.stamp}.joined(separator:"|") as NSString
  if let ready=done.object(forKey:key){return ready}
  let art=found.compactMap{library.thumbnail($0)};guard !art.isEmpty else{return nil}
  let w:CGFloat=148,h:CGFloat=112
  let cells:[CGRect]=art.count==1 ? [CGRect(x:0,y:0,width:w,height:h)]:art.count==2 ? [CGRect(x:0,y:0,width:w/2,height:h),CGRect(x:w/2,y:0,width:w/2,height:h)]
   :art.count==3 ? [CGRect(x:0,y:0,width:w/2,height:h),CGRect(x:w/2,y:h/2,width:w/2,height:h/2),CGRect(x:w/2,y:0,width:w/2,height:h/2)]
   :[CGRect(x:0,y:h/2,width:w/2,height:h/2),CGRect(x:w/2,y:h/2,width:w/2,height:h/2),CGRect(x:0,y:0,width:w/2,height:h/2),CGRect(x:w/2,y:0,width:w/2,height:h/2)]
  let out=NSImage(size:NSSize(width:w,height:h));out.lockFocus();NSGraphicsContext.current?.imageInterpolation = .high
  for (image,cell) in zip(art,cells){ // fills its cell, from the middle
   let k=max(cell.width/image.size.width,cell.height/image.size.height),s=CGSize(width:cell.width/k,height:cell.height/k)
   image.draw(in:cell,from:CGRect(x:(image.size.width-s.width)/2,y:(image.size.height-s.height)/2,width:s.width,height:s.height),operation:.copy,fraction:1)
  }
  out.unlockFocus();done.setObject(out,forKey:key);return out
 }
}
/// How one key looks.
struct ListKeyFace:View{
 let list:Playlist,picture:NSImage?
 let side:CGFloat,on:Bool
 var pressed=false,aimed=false,naming=false
 @Environment(\.caseID) private var skin
 var body:some View{
  let cap=Cap(skin),scale=side/74,plate=(side*0.28).rounded(),shape=RoundedRectangle(cornerRadius:Cap.radius),down=on || pressed
  let own=[Playlist.all,Playlist.stars].contains(list.id) || picture==nil
  ZStack(alignment:.bottom){
   ZStack{
    if own{
     cap.body(on ? 0:0.05,list.id)
     let ink=cap.sheet && ![7,8,10,14,15].contains(cap.id) || [9,11].contains(cap.id) ? Color(hex:cap.ink):CaseStyle(skin).text
     let light=[3,9,11,13].contains(cap.id)
     Image(systemName:list.icon).font(.system(size:24*scale,weight:.semibold)).foregroundStyle(ink)
      .shadow(color:light ? .white.opacity(cap.id==11 ? 0.3:0.7):.black.opacity(0.8),radius:0.4,y:0.8)
    }else if let picture{Color.clear.overlay{Image(nsImage:picture).resizable().interpolation(.high).scaledToFill()}.clipped()}
    if own,let trim=cap.trim{RoundedRectangle(cornerRadius:1.4).inset(by:2.4).stroke(LinearGradient(colors:[Color(hex:trim),Color(hex:trim).mixed(.black,0.3),Color(hex:trim).mixed(.black,0.1)],startPoint:.topLeading,endPoint:.bottomTrailing).opacity(0.8),lineWidth:0.7)}
    if !own,!on{Color.black.opacity(0.16)}
   }.frame(width:side,height:side-plate).frame(maxHeight:.infinity,alignment:.top)
   // the name: on a plate of the style, and on a lit display like the others of the app while the list is on show
   ZStack(alignment:.top){
    if on{
     LinearGradient(colors:[Color(hex:0x080807),CaseStyle(skin).shade],startPoint:.topLeading,endPoint:.bottomTrailing)
     RadialGradient(colors:[CaseStyle(skin).glow.opacity(0.2),.clear],center:.center,startRadius:0,endRadius:side*0.55)
     LinearGradient(colors:[.black.opacity(0.8),.clear],startPoint:.top,endPoint:.bottom).frame(height:4*scale)
    }else{
     LinearGradient(colors:[Color(hex:cap.plate.0),Color(hex:cap.plate.1)],startPoint:.top,endPoint:.bottom)
     if cap.id==13{Stock.sheet(13).resizable(resizingMode:.tile).opacity(0.35)}
     Rectangle().fill(.white.opacity([12,14,1,6,10].contains(cap.id) ? 0.2:0.6)).frame(height:0.7)
    }
    if !naming{
     Word(list.name,cap:(side>60 ? 6.9:6.2)*(cap.id==6 ? 0.88:1)).truncationMode(.tail).minimumScaleFactor(0.78)
      .foregroundStyle(on ? CaseStyle(skin).glow.mixed(.white,0.25):Color(hex:cap.ink)).shadow(color:on ? CaseStyle(skin).glow.opacity(0.6):.clear,radius:3)
      .padding(.horizontal,4*scale).frame(maxWidth:.infinity).frame(height:plate)
    }
   }.frame(width:side,height:plate).overlay(alignment:.top){Rectangle().fill(.black.opacity(0.75)).frame(height:0.8).offset(y:-0.8)}
  }.frame(width:side,height:side).clipShape(shape)
  .overlay{shape.strokeBorder(Cap.edge(down),lineWidth:1)}
  .overlay(alignment:.top){if down{LinearGradient(colors:[.black.opacity(0.62),.clear],startPoint:.top,endPoint:.bottom).frame(height:8*scale).clipShape(shape)}}
  .overlay{if aimed{shape.fill(CaseStyle(skin).glow.opacity(0.28)).overlay(shape.strokeBorder(CaseStyle(skin).glow,lineWidth:2))}}
  .compositingGroup().shadow(color:.black.opacity(down ? 0:0.75),radius:1.2,y:1.4).offset(y:down ? 0.8:0)
 }
}
/// Keys of one size, one below the other.
private struct Bank:Layout{
 let side:CGFloat,gap:CGFloat=3
 func sizeThatFits(proposal:ProposedViewSize,subviews:Subviews,cache:inout ())->CGSize{CGSize(width:side,height:max(0,CGFloat(subviews.count)*(side+gap)-gap))}
 func placeSubviews(in b:CGRect,proposal:ProposedViewSize,subviews:Subviews,cache:inout ()){
  for (i,v) in subviews.enumerated(){v.place(at:CGPoint(x:b.minX,y:b.minY+CGFloat(i)*(side+gap)),proposal:.init(width:side,height:side))}
 }
}
/// Something that hangs from the mouse: a song on its way to a list, or a list on its way to another place.
final class Haul:ObservableObject{
 enum Load{case song(Entry),list(String)}
 @Published var load:Load?{didSet{if load==nil{clock?.invalidate();clock=nil}}}
 @Published var aim:String? // the list below the mouse that would take the song
 final class Spot:ObservableObject{@Published var at=CGPoint.zero} // apart: only what hangs there is drawn anew
 let spot=Spot()
 var bank=CGRect.zero,rack=CGRect.zero,side:CGFloat=74 // where the keys lie, and what one sees of them
 private var last=Date.distantPast,clock:Timer?
 var song:Bool{if case .song?=load{return true};return false}
 /// The place below the mouse. A place stays where it is while the keys change theirs.
 private func place(at p:CGPoint)->Int?{
  guard rack.contains(p),bank.contains(p) else{return nil}
  return Int((p.y-bank.minY)/(side+3))
 }
 /// Again now and then, for a mouse that rests at the end of the keys, or on keys that went on below it.
 func move(_ p:CGPoint,_ lists:Playlists,reduced:Bool,scroll:@escaping(Bool)->Void){
  clock?.invalidate();clock=Timer.scheduledTimer(withTimeInterval:0.24,repeats:true){[weak self] _ in self?.look(p,lists,reduced,scroll)}
  spot.at=p;look(p,lists,reduced,scroll)
 }
 private func look(_ p:CGPoint,_ lists:Playlists,_ reduced:Bool,_ scroll:(Bool)->Void){
  let under=place(at:p).flatMap{lists.lists.indices.contains($0) ? $0:nil}
  switch load{
  case .song?:let new=under.map{lists.lists[$0]}.flatMap{$0.takes ? $0.id:nil};if new != aim{aim=new}
  case .list(let id)?:if let under,lists.lists[under].id != id{withAnimation(reduced ? nil:.spring(response:0.28,dampingFraction:0.82)){lists.move(id,to:under,saving:false)}}
  case nil:return
  }
  // near the end of the keys: on to the next ones
  if rack.insetBy(dx:-4,dy:-14).contains(p),p.y<rack.minY+16 || p.y>rack.maxY-16,Date().timeIntervalSince(last)>0.22{last=Date();scroll(p.y>rack.midY)}
 }
 func drop(_ lists:Playlists){
  if case .song(let e)?=load,let aim{if aim==Playlist.stars{if !lists.starred(e.name){lists.star(e.name)}}else{lists.add(e.name,to:aim)}}
  if case .list?=load{lists.settle()}
  load=nil;aim=nil
 }
}
/// What hangs from the mouse.
struct HaulView:View{
 @ObservedObject var haul:Haul
 let lists:Playlists,library:Library,side:CGFloat,picture:(Playlist)->NSImage?
 private struct Hang<V:View>:View{
  @ObservedObject var spot:Haul.Spot
  @ViewBuilder let what:V
  var body:some View{what.position(x:spot.at.x,y:spot.at.y)}
 }
 @Environment(\.caseID) private var skin
 var body:some View{
  Group{
   switch haul.load{
   case .song(let e)?:
    Hang(spot:haul.spot){
     HStack(spacing:8){
      if !e.cover.isEmpty,let im=library.thumbnail(e){Image(nsImage:im).resizable().scaledToFill().frame(width:30,height:30).clipShape(RoundedRectangle(cornerRadius:3))}else{Image(systemName:"music.note").frame(width:30,height:30)}
      Text(e.title).font(.system(size:12,weight:.semibold)).lineLimit(1).frame(maxWidth:150,alignment:.leading).fixedSize(horizontal:true,vertical:false)
      if haul.aim != nil{Image(systemName:"plus.circle.fill").font(.system(size:14)).foregroundStyle(CaseStyle(skin).glow)}
     }.foregroundStyle(CaseStyle(skin).text).padding(5).padding(.trailing,4).glassPanel().shadow(color:.black.opacity(0.7),radius:6,y:4).fixedSize().offset(x:14,y:20)
    }
   case .list(let id)?:if let l=lists[id]{Hang(spot:haul.spot){ListKeyFace(list:l,picture:picture(l),side:side,on:false).scaleEffect(1.05).shadow(color:.black.opacity(0.7),radius:7,y:5)}}
   case nil:EmptyView()
   }
  }.allowsHitTesting(false).accessibilityHidden(true)
 }
}
/// All the keys, in a tray beside the songs.
struct ListKeys:View{
 @ObservedObject var lists:Playlists
 @ObservedObject var haul:Haul
 let library:Library,wide:Bool,searching:Bool,player:Player
 let picture:(Playlist)->NSImage?
 let ask:(Playlist)->Void // before it is deleted
 @State private var pressed:String?
 @State private var naming:String?
 @State private var name=""
 @FocusState private var writing:Bool
 @Environment(\.caseID) private var skin
 @Environment(\.accessibilityReduceMotion) private var reduced
 static func side(_ wide:Bool)->CGFloat{wide ? 74:56}
 static func width(_ wide:Bool)->CGFloat{side(wide)+8}
 private var side:CGFloat{Self.side(wide)}
 private func rename(_ l:Playlist){name=l.name;naming=l.id;DispatchQueue.main.async{writing=true}}
 private func named(){if let naming{lists.rename(naming,name)};stop()}
 private func stop(){naming=nil;writing=false;player.typing=false}
 private func deeds(_ l:Playlist)->[Deed]{
  l.fixed ? []:[Deed(title:"Rename…",icon:"pencil"){rename(l)},Deed(title:"Delete Playlist…",icon:"trash",grave:true,apart:true){if l.songs.isEmpty{gone(l)}else{ask(l)}}]
 }
 private func gone(_ l:Playlist){withAnimation(reduced ? nil:.easeInOut(duration:0.2)){lists.delete(l.id)}}
 var body:some View{
  let cap=Cap(skin),lit=searching ? Playlist.all:lists.current,moved:String?={if case .list(let id)?=haul.load{return id};return nil}()
  VStack(spacing:3){
   ScrollViewReader{reader in
    ScrollView(.vertical,showsIndicators:false){
     Bank(side:side){
      ForEach(lists.lists){l in
       ListKeyFace(list:l,picture:picture(l),side:side,on:lit==l.id,pressed:pressed==l.id,aimed:haul.aim==l.id,naming:naming==l.id)
       .overlay(alignment:.bottom){
        if naming==l.id{
         TextField("",text:$name).textFieldStyle(.plain).font(.system(size:side>60 ? 10:9,weight:.semibold)).multilineTextAlignment(.center).foregroundStyle(.white)
         .focused($writing).onSubmit(named).onExitCommand(perform:stop)
         .padding(.horizontal,3).frame(width:side-4,height:side*0.28-3).background(.black.opacity(0.82),in:RoundedRectangle(cornerRadius:2)).padding(.bottom,2)
         .onChange(of:writing){player.typing=writing;if !writing,naming==l.id{named()}}
        }
       }
       .background{if naming==l.id{Elsewhere(act:named)}}
       .opacity(moved==l.id ? 0.25:haul.song && !l.takes ? 0.5:1)
       .contentShape(Rectangle())
       .gesture(DragGesture(minimumDistance:0,coordinateSpace:.named("shelf"))
        .onChanged{g in
         if naming != nil{if naming != l.id{named()};return}
         if haul.load==nil{
          if hypot(g.translation.width,g.translation.height)<5{if pressed != l.id{pressed=l.id};return}
          pressed=nil;haul.load = .list(l.id)
         }
         haul.move(g.location,lists,reduced:reduced){scroll(reader,$0)}
        }
        .onEnded{g in
         if haul.load != nil{haul.drop(lists)}else if pressed==l.id{
          lists.current=l.id
          // a click on the name is for another one
          if !l.fixed,(g.location.y-haul.bank.minY).truncatingRemainder(dividingBy:side+3)>side-(side*0.28).rounded(){rename(l)}
         }
         pressed=nil
        },including:naming==l.id ? .subviews:.all)
       .choices(deeds(l))
       .help(l.name+(l.id==Playlist.all ? "":l.takes ? "  ·  drag songs here":""))
       .part("key."+l.id)
       .accessibilityElement(children:naming==l.id ? .contain:.ignore).accessibilityLabel(l.name).accessibilityAddTraits(lit==l.id ? [.isButton,.isSelected]:.isButton).accessibilityAction{lists.current=l.id}
       .id(l.id).transition(.scale(scale:0.7).combined(with:.opacity))
      }
     }.onGeometryChange(for:CGRect.self){$0.frame(in:.named("shelf"))}action:{haul.bank=$0;haul.side=side}
     .padding(.bottom,1)
    }
    .frame(maxHeight:.infinity).clipShape(RoundedRectangle(cornerRadius:Cap.radius))
    .onGeometryChange(for:CGRect.self){$0.frame(in:.named("shelf"))}action:{haul.rack=$0}
    .part("keys")
    .onChange(of:lists.current){withAnimation(reduced ? nil:.easeInOut(duration:0.25)){reader.scrollTo(lists.current)}}
    .onReceive(NotificationCenter.default.publisher(for:.haulScroll)){note in if let down=note.object as? Bool{scroll(reader,down)}}
    .safeAreaInset(edge:.bottom,spacing:3){
     Button{
      let id=withAnimation(reduced ? nil:.easeOut(duration:0.2)){lists.make()}
      DispatchQueue.main.async{if let l=lists[id]{rename(l)}}
      // once it has its place
      DispatchQueue.main.asyncAfter(deadline:.now()+0.08){withAnimation(reduced ? nil:.easeInOut(duration:0.2)){reader.scrollTo(id,anchor:.bottom)}}
     }label:{
      Image(systemName:"plus").font(.system(size:wide ? 12:10,weight:.bold))
     }.buttonStyle(AddKey(cap:cap,height:wide ? 22:17)).help("New playlist").accessibilityLabel("New playlist").part("newlist")
    }
   }
  }.padding(4).frame(width:Self.width(wide)).frame(maxHeight:.infinity).background{Color.clear.glassPanel()}.part("rack") // behind the keys, so that its light does not fall below them
 }
 /// One row on, up or down.
 private func scroll(_ reader:ScrollViewProxy,_ down:Bool){
  let row=side+3,first=(haul.rack.minY-haul.bank.minY)/row,last=(haul.rack.maxY-haul.bank.minY+3)/row // rows in sight
  let i=Int(down ? (last+0.05).rounded(.down):(first-0.05).rounded(.up)-1),all=lists.lists
  let next=all.indices.contains(i) ? all[i]:nil
  if let next{withAnimation(.easeOut(duration:0.2)){reader.scrollTo(next.id,anchor:down ? .bottom:.top)}}
 }
}
extension Notification.Name{static let haulScroll=Notification.Name("Turnaround.haulScroll")}
/// Tells of a click anywhere but on this place. The click goes on to what it was meant for.
private struct Elsewhere:NSViewRepresentable{
 let act:()->Void
 final class Spot:NSView{
  var act:()->Void={},monitor:Any?,gone:NSObjectProtocol?
  override func hitTest(_ point:NSPoint)->NSView?{nil}
  override func viewDidMoveToWindow(){
   super.viewDidMoveToWindow();end();guard window != nil else{return}
   monitor=NSEvent.addLocalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown,.otherMouseDown]){[weak self] e in
    if let self,e.window !== self.window || !self.bounds.contains(self.convert(e.locationInWindow,from:nil)){self.act()}
    return e
   }
   gone=NotificationCenter.default.addObserver(forName:NSApplication.didResignActiveNotification,object:nil,queue:.main){[weak self] _ in self?.act()}
  }
  func end(){if let monitor{NSEvent.removeMonitor(monitor)};if let gone{NotificationCenter.default.removeObserver(gone)};monitor=nil;gone=nil}
  deinit{end()}
 }
 func makeNSView(context:Context)->Spot{let v=Spot();v.act=act;return v}
 func updateNSView(_ v:Spot,context:Context){v.act=act}
 static func dismantleNSView(_ v:Spot,coordinator:()){v.end()}
}
private struct AddKey:ButtonStyle{
 let cap:Cap,height:CGFloat
 func makeBody(configuration:Configuration)->some View{
  let down=configuration.isPressed,shape=RoundedRectangle(cornerRadius:Cap.radius)
  configuration.label.foregroundStyle(Color(hex:cap.ink)).frame(maxWidth:.infinity).frame(height:height)
  .background(LinearGradient(colors:[Color(hex:cap.plate.0),Color(hex:cap.plate.1)],startPoint:.top,endPoint:.bottom)).clipShape(shape)
  .overlay(shape.strokeBorder(Cap.edge(down),lineWidth:1))
  .compositingGroup().shadow( // as one piece, or the edge throws a shadow into the key
   color:.black.opacity(down ? 0:0.7),radius:1.2,y:1.2).offset(y:down ? 0.8:0).contentShape(Rectangle())
 }
}
