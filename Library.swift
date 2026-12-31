import SwiftUI
extension Notification.Name{static let findSong=Notification.Name("Turnaround.findSong")}
struct Entry:Decodable,Identifiable{
 let name:String,title:String,artist:String,album:String,cover:String,stamp:String
 let date:Double,length:Double
 var id:String{name}
 var src:URL{Places.file(name)}
 func matches(_ words:[Substring])->Bool{
 let text=title+"\n"+artist+"\n"+album+"\n"+name
 return words.allSatisfy{text.range(of:$0,options:[.caseInsensitive,.diacriticInsensitive,.widthInsensitive]) != nil}
 }
 var time:String{let s=Int(Edit.of(src)?.total ?? length);return String(format:"%d:%02d",s/60,s%60)}
}
class Library:ObservableObject{
 @Published var entries=[Entry]()
 private let artwork=NSCache<NSString,NSImage>()
 func thumbnail(_ row:Entry)->NSImage?{
 let key=(row.cover+row.stamp) as NSString
 if let cached=artwork.object(forKey:key){return cached}
 guard let image=NSImage(contentsOfFile:row.cover) else{return nil}
 artwork.countLimit=80;artwork.setObject(image,forKey:key)
 return image
 }
 /// Shows the cover as the file's icon in Finder. The song has not changed, so its modification time is put back to the
 /// nanosecond: the library, the downloader and the waveforms all recognise a file by it.
 static func dress(_ file:URL,_ cover:String)->Bool{
 guard let art=NSImage(contentsOfFile:cover),art.size.width>0,art.size.height>0 else{return false}
 let side=max(art.size.width,art.size.height)
 let icon=NSImage(size:NSSize(width:side,height:side),flipped:false){_ in
 art.draw(in:NSRect(x:(side-art.size.width)/2,y:(side-art.size.height)/2,width:art.size.width,height:art.size.height));return true
 }
 var info=stat();guard stat(file.path,&info)==0 else{return false}
 let done=NSWorkspace.shared.setIcon(icon,forFile:file.path,options:[])
 let times=[info.st_atimespec,info.st_mtimespec];utimensat(AT_FDCWD,file.path,times,0)
 return done
 }
 var task=UUID()
 private var looking=false,again=false
 /// One look at a time: many downloads may arrive together.
 func refresh(){
 if looking{again=true;return}
 looking=true;let tag=UUID();task=tag
 DispatchQueue.global(qos:.utility).async{
 let proc=Process(),pipe=Pipe()
 proc.executableURL=runtime;proc.arguments=["-I",Bundle.main.path(forResource:"library",ofType:"py")!,"--list"]+Places.others.map(\.path)
 proc.standardOutput=pipe
 do{try proc.run()}catch{DispatchQueue.main.async{self.looking=false};return}
 let data=pipe.fileHandleForReading.readDataToEndOfFile()
 proc.waitUntilExit()
 let list=data.split(separator:10).compactMap{try? JSONDecoder().decode(Entry.self,from:Data($0))}.sorted{$0.date>$1.date}
 DispatchQueue.main.async{
 self.looking=false
 let list=list.filter(Library.belongs) // it may have been taken out while this was looking
 if self.again{self.again=false;self.entries=list;self.refresh();return}
 self.entries=list
 Player.warm(list.map{$0.src})
 self.dressNext(list.filter{!$0.cover.isEmpty && UserDefaults.standard.string(forKey:"icon."+$0.name) != $0.stamp}[...],tag)
 }
 }
 }
 /// One song at a time (each takes about a tenth of a second), so that the window never freezes.
 private func dressNext(_ rest:ArraySlice<Entry>,_ tag:UUID){
 guard tag==task,let entry=rest.first else{return}
 if Library.dress(entry.src,entry.cover){UserDefaults.standard.set(entry.stamp,forKey:"icon."+entry.name)}
 DispatchQueue.main.asyncAfter(deadline:.now()+0.1){self.dressNext(rest.dropFirst(),tag)}
 }
}
// MARK: taking a song out
extension Library{
 /// A song taken out of the library keeps its file where it is, and the file carries this mark. A new file of the same
 /// name does not, so it is never kept out by mistake.
 private static let mark="local.turnaround.removed"
 static func isOut(_ file:URL)->Bool{getxattr(file.path,mark,nil,0,0,0)>=0}
 /// Asked for again: opened and added, or downloaded once more.
 static func takeBack(_ file:URL){removexattr(file.path,mark,0)}
 private static func belongs(_ entry:Entry)->Bool{fm.fileExists(atPath:entry.src.path) && !isOut(entry.src)}
 func takeOut(_ entry:Entry) throws{
 if fm.fileExists(atPath:entry.src.path),setxattr(entry.src.path,Library.mark,"1",1,0,0) != 0{throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno))}
 entries.removeAll{$0.name==entry.name};Playlists.shared.forget(entry.name)
 }
 /// To the Trash. The folder of the album goes along when nothing else is in it, so that both can be brought back together.
 func delete(_ entry:Entry,keepFolder:Bool) throws{
 let file=entry.src,album=file.deletingLastPathComponent()
 if fm.fileExists(atPath:file.path){
 let others=(try? fm.contentsOfDirectory(atPath:album.path))?.filter{$0 != ".DS_Store" && $0 != file.lastPathComponent}
 let alone=others?.isEmpty==true && Places.isRoot(album.deletingLastPathComponent())
 let part=Edit.of(file)
 try fm.trashItem(at:alone && !keepFolder ? album:file,resultingItemURL:nil)
 Edit.forget(file,part)
 }
 entries.removeAll{$0.name==entry.name};Playlists.shared.forget(entry.name)
 }
}
extension Job{
 /// A song that is playing goes on until it is paused or over, then the player is empty. One that is not playing leaves at once.
 func takeOut(_ entry:Entry,of library:Library) throws{
 let same=here(entry)
 try library.takeOut(entry)
 if same(added){added=nil}
 guard same(player.file) else{return}
 let leave={[weak self] in
 guard let self,same(self.player.file),Library.isOut(entry.src) else{return} // it may have been added again meanwhile
 self.player.unload()
 if same(self.local){self.local=nil}
 }
 if player.isPlaying{player.parting=leave}else{leave()}
 }
 func delete(_ entry:Entry,of library:Library) throws{
 let same=here(entry),playing=same(player.file),opened=same(local),fresh=same(saved),video=same(videoURL) // while the file is there
 try library.delete(entry,keepFolder:running) // a download may be about to put something in it
 if playing{player.unload()}
 if opened{local=nil;added=nil}
 if fresh{saved=nil}
 if video{videoURL=nil}
 }
 private func here(_ entry:Entry)->(URL?)->Bool{
 let path=entry.src.resolvingSymlinksInPath().path
 return{$0?.resolvingSymlinksInPath().path==path}
 }
}
// MARK: one song after the other
extension Job{
 static let autoplay="autoplay"
 func play(_ entry:Entry,from list:String){
  if !running{local=nil;added=nil;link="";videoURL=nil;ready=false;status=""}
  origin=(entry.name,list)
  player.load(entry.name,autoplay:true,fromStart:true)
 }
 /// The song is over: the one below it in its list. After the last one it is quiet.
 func goOn(_ library:Library){
  guard UserDefaults.standard.object(forKey:Job.autoplay) as? Bool ?? true,let file=player.file?.resolvingSymlinksInPath().path else{return}
  let known=Dictionary(library.entries.map{($0.name,$0)},uniquingKeysWith:{a,_ in a})
  func here(_ e:Entry)->Bool{e.src.resolvingSymlinksInPath().path==file}
  var list=Playlist.all,rows=library.entries
  if let origin,let e=known[origin.song],here(e),let l=Playlists.shared[origin.list],l.id != Playlist.all{
   let own=l.songs.compactMap{known[$0]}
   if own.contains(where:here){list=l.id;rows=own}
  }
  guard let i=rows.firstIndex(where:here),let next=rows[(i+1)...].first(where:{fm.fileExists(atPath:$0.src.path)}) else{return}
  let typed=link // an address that waits in the field stays there
  play(next,from:list);if !running,!typed.isEmpty,typed != finishedLink{link=typed}
 }
}
/// A key of the case that stays down and lights up while it is on.
struct LitKey:ButtonStyle{
 let on:Bool,skin:Int
 var size:CGFloat=9,height:CGFloat=18
 var lamp=true // one that only does something has none
 func makeBody(configuration:Configuration)->some View{
  let style=CaseStyle(skin),down=on || configuration.isPressed
  HStack(spacing:height*0.3){
   if lamp{KeyLamp(on:on,side:height>24 ? 6:5)}
   configuration.label.environment(\.keyCap,size*0.72)
  }
  .foregroundStyle(on ? style.glow.mixed(.white,0.25):style.text.opacity(lamp ? 0.9:1)).shadow(color:on ? style.glow.opacity(0.6):.clear,radius:3)
  .padding(.horizontal,height*0.42).frame(height:height).offset(y:down ? 0.6:0)
  .background(LowFace(down:down,on:on)).padding(1).background(RoundedRectangle(cornerRadius:3).fill(.black.opacity(0.85)))
  .contentShape(Rectangle().inset(by:-3)).environment(\.caseID,style.id)
 }
}
/// A key that stays down while it is on, like those of the playlists.
private struct AutoplayKey:View{
 @AppStorage(Job.autoplay) private var on=true
 @Environment(\.caseID) private var skin
 @Environment(\.accessibilityReduceMotion) private var reduced
 var body:some View{
  Button{withAnimation(reduced ? nil:.easeOut(duration:0.12)){on.toggle()}}label:{
   Word("AUTOPLAY").fixedSize()
  }.buttonStyle(LitKey(on:on,skin:skin)).help(on ? "Autoplay is on: the next song in the list follows":"Autoplay is off: play stops after each song")
  .accessibilityLabel("Autoplay").accessibilityValue(on ? "On":"Off").accessibilityAddTraits(.isToggle)
 }
}
/// Scissors, points up.
struct Scissors:View{
 let ink:Color
 var body:some View{
  Canvas{c,s in
   var c=c;c.scaleBy(x:s.width/18,y:s.height/18)
   func path(_ p:[(CGFloat,CGFloat)])->Path{var o=Path();o.addLines(p.map{CGPoint(x:$0.0,y:$0.1)});return o}
   for m in [CGFloat(1),-1]{ // one half and its mirror image
    func at(_ x:CGFloat,_ y:CGFloat)->(CGFloat,CGFloat){(9+m*x,y)}
    let pen=StrokeStyle(lineWidth:1.25,lineCap:.round,lineJoin:.round)
    c.stroke(Path(ellipseIn:CGRect(x:9+m*4.1-2.3,y:11.9,width:4.6,height:4.6)),with:.color(ink),style:pen)
    c.stroke(path([at(2.8,12.2),at(0,8.4)]),with:.color(ink),style:pen)
    c.fill(path([at(4.4,0.8),at(4.7,3.6),at(0.9,9.8),at(-0.9,8.8)]),with:.color(ink))
   }
  }.frame(width:17,height:17)
 }
}
private struct RowKey<Face:View>:View{
 let ink:Color,name:String,title:String,act:()->Void
 @ViewBuilder let face:(Color)->Face
 @State private var over=false
 var body:some View{
  Button(action:act){face(over ? EditTape.tint:ink.opacity(0.78)).frame(width:28,height:38).contentShape(Rectangle())}
  .buttonStyle(.plain).onHover{over=$0}.help(name).accessibilityLabel(name+": "+title)
 }
}
struct Shelf:View{
 @Environment(\.caseID) private var skin
 private var ivory:Color{CaseStyle(skin).text}
 private var fire:Color{CaseStyle(skin).glow}
 @ObservedObject var library:Library
 let imported:URL?
 @State private var playing:URL?
 private var current:URL?{imported ?? playing}
 @State private var query=""
 @FocusState private var searching:Bool
 @ObservedObject private var lists=Playlists.shared
 @StateObject private var haul=Haul()
 @State private var ending:Playlist?
 @State private var parting=false
 let player:Player
 @Environment(\.accessibilityReduceMotion) private var reduced
 let wide:Bool
 let pick:(Entry)->Void
 let edit:(Entry)->Void
 let takeOut:(Entry) throws->Void
 let delete:(Entry) throws->Void
 @State private var doomed:Entry?
 @State private var asking=false
 @State private var tossing=false
 @State private var trouble=""
 @State private var failed=false
 private func attempt(_ what:String,_ entry:Entry,_ act:(Entry) throws->Void){
 do{try withAnimation(reduced ? nil:.easeInOut(duration:0.2)){try act(entry)}}
 catch{trouble="Couldn’t "+what+" “"+entry.title+"”. "+error.localizedDescription;failed=true}
 }
 var body:some View{
 let words=query.split(whereSeparator:{$0.isWhitespace})
 let known=Dictionary(library.entries.map{($0.name,$0)},uniquingKeysWith:{a,_ in a}),list=lists.now
 // a search looks through everything
 let visible = !words.isEmpty || list.id==Playlist.all ? library.entries.filter{$0.matches(words)}:list.songs.compactMap{known[$0]}
 let picture:(Playlist)->NSImage?={Mosaic.picture($0,known,library)}
 VStack(spacing:7){
 HStack{
 Word("LIBRARY",cap:8.2).engraved().part("library")
 Spacer()
 AutoplayKey().part("autoplay").padding(.trailing,3)
 HStack(spacing:5){
 Image(systemName:"magnifyingglass").font(.system(size:10,weight:.bold)).foregroundStyle(ivory.opacity(0.6))
 TextField("",text:$query,prompt:Text("Search").foregroundColor(ivory.opacity(0.42))).textFieldStyle(.plain).font(.system(size:12)).foregroundStyle(ivory)
 .focused($searching).onSubmit{if !query.isEmpty,let first=visible.first{pick(first)}}
 .onExitCommand{query="";searching=false}.accessibilityLabel("Search library")
 if !query.isEmpty{
 Button{query=""}label:{Image(systemName:"xmark.circle.fill").font(.system(size:11)).foregroundStyle(ivory.opacity(0.6)).contentShape(Rectangle())}
 .buttonStyle(.plain).help("Clear").accessibilityLabel("Clear search")
 }
 }.padding(.horizontal,7).frame(width:190,height:18).glassPanel(3)
 .part("search").onTapGesture{searching=true}.help("Search by title, artist, or album  (⌘F)")
 .onChange(of:searching){player.typing=searching}
 .onReceive(NotificationCenter.default.publisher(for:.findSong)){_ in searching=true}
 }
 HStack(spacing:8){
 ListKeys(lists:lists,haul:haul,library:library,wide:wide,searching:!words.isEmpty,player:player,picture:picture){ending=$0;parting=true}
 Group{
 if visible.isEmpty{
 Text(!words.isEmpty ? "No matches":list.id==Playlist.stars ? "No favorites yet":list.takes ? "Drag songs here":"What you download lands here").font(.system(size:12)).foregroundStyle(ivory.opacity(0.72)).frame(maxWidth:.infinity,maxHeight:.infinity)
 }else{
 ScrollView(.vertical){rows(visible)}.id(words.isEmpty ? list.id:"search")
 }
 }.frame(maxWidth:.infinity,maxHeight:.infinity).clipShape(RoundedRectangle(cornerRadius:4)).glassPanel().part("list")
 }
 }.padding(12).background(Plate(bottom:wide ? 6:16,lie:.shelf)).part("shelf")
 .coordinateSpace(name:"shelf")
 .overlay{HaulView(haul:haul,lists:lists,library:library,side:ListKeys.side(wide),picture:picture)}
 .onReceive(player.$file.removeDuplicates()){playing=$0}
 .onReceive(NotificationCenter.default.publisher(for:.edited)){_ in library.refresh()}
 .ask($asking,"Delete “"+(doomed?.title ?? "")+"”?",note:"The file will be moved to the Trash.",[.init(title:"Move to Trash",kind:.grave){if let doomed{attempt("delete",doomed,delete)}}])
 .ask($tossing,"Remove “"+(doomed?.title ?? "")+"”?",note:"Remove from Library only takes it off the list: the file stays in its folder.",(out==nil ? []:[
 .init(title:"Remove from “"+list.name+"”"){if let doomed{out?(doomed)}}])+[
 .init(title:"Remove from Library"){if let doomed{attempt("remove",doomed,takeOut)}},
 .init(title:"Move File to Trash",kind:.grave){if let doomed{attempt("delete",doomed,delete)}}])
 .ask($parting,"Delete “"+(ending?.name ?? "")+"”?",note:ending?.id==Playlist.stars ? "All stars are taken off. The songs stay in the library.":"The songs stay in the library.",[.init(title:"Delete Playlist",kind:.grave){if let ending{withAnimation(reduced ? nil:.easeInOut(duration:0.2)){lists.delete(ending.id)}}}])
 .tell($failed,trouble)
 }
 /// Takes a song off the list that is on show. There is none when all songs are on show.
 private var out:((Entry)->Void)?{
 let l=lists.now;guard l.id != Playlist.all,query.allSatisfy(\.isWhitespace) else{return nil}
 return{e in withAnimation(reduced ? nil:.easeInOut(duration:0.2)){lists.take(e.name,from:l.id)}}
 }
 private func deeds(_ row:Entry)->[Deed]{
 var all=[Deed(title:"Trim…",icon:"arrow.left.and.right.square"){edit(row)},
 Deed(title:"Show in Finder",icon:"folder"){NSWorkspace.shared.activateFileViewerSelecting([row.src])}]
 let out=out
 if let out{all.append(Deed(title:"Remove from “"+lists.now.name+"”",icon:"text.badge.minus",apart:true){out(row)})}
 all.append(Deed(title:"Remove from Library",icon:"minus.circle",apart:out==nil){attempt("remove",row,takeOut)})
 all.append(Deed(title:"Delete File…",icon:"trash",grave:true){doomed=row;asking=true})
 return all
 }
 func rows(_ visible:[Entry])->some View{
 LazyVStack(spacing:2){
 ForEach(visible){row in
 HStack(spacing:7){
 HStack(spacing:11){
 Circle().fill(current==row.src ? fire:.black).frame(width:6,height:6).shadow(color:current==row.src ? fire:.clear,radius:3).animation(reduced ? nil:.easeInOut(duration:0.19),value:current==row.src)
 if !row.cover.isEmpty,let im=library.thumbnail(row){Image(nsImage:im).resizable().scaledToFill().frame(width:38,height:38).clipShape(RoundedRectangle(cornerRadius:4))}else{Image(systemName:"music.note").frame(width:38,height:38)}
 VStack(alignment:.leading,spacing:2){
 Text(row.title).font(.system(size:13,weight:.semibold)).lineLimit(1)
 Text(row.artist+" · "+row.album).font(.system(size:11)).foregroundStyle(.secondary).lineLimit(1)
 }
 Spacer()
 }.contentShape(Rectangle()).onTapGesture{pick(row)}
 .gesture(DragGesture(minimumDistance:6,coordinateSpace:.named("shelf")) // to a list
 .onChanged{g in
 if haul.load==nil{haul.spot.at=g.location;haul.load = .song(row)}
 haul.move(g.location,lists,reduced:reduced){NotificationCenter.default.post(name:.haulScroll,object:$0)}
 }.onEnded{_ in haul.drop(lists)})
 if wide{
 HStack(spacing:0){
 RowKey(ink:ivory,name:"Remove or delete",title:row.title,act:{doomed=row;tossing=true}){Image(systemName:"trash").font(.system(size:13)).foregroundStyle($0)}
 RowKey(ink:ivory,name:"Edit",title:row.title,act:{edit(row)}){Scissors(ink:$0)}
 }
 }
 if wide{
 Button{NSWorkspace.shared.activateFileViewerSelecting([row.src])}label:{
 HStack(spacing:5){
 Image(systemName:"folder").font(.system(size:12))
 Text(row.src.pathExtension.uppercased()).font(.system(size:10,design:.monospaced)).frame(minWidth:25,alignment:.leading)
 }.foregroundStyle(ivory.opacity(0.78)).frame(height:38).contentShape(Rectangle())
 }.buttonStyle(.plain).fixedSize().help("Show in Finder: "+row.src.lastPathComponent).accessibilityLabel("Show in Finder: "+row.title)
 }
 Text(row.time).foregroundStyle(ivory).font(.system(size:12,design:.monospaced)).fixedSize().onTapGesture{pick(row)}
 let marked=lists.starred(row.name)
 Button{
 withAnimation(reduced ? nil:.easeInOut(duration:0.2)){lists.star(row.name)}
 }label:{
 Image(systemName:marked ? "star.fill":"star")
 .foregroundStyle(marked ? Color(hex:0xf4c26c):ivory.opacity(0.5))
 .shadow(color:marked ? .orange.opacity(0.42):.clear,radius:4).frame(width:30,height:38).contentShape(Rectangle())
 }.buttonStyle(.plain).help(marked ? "Remove from favorites":"Add to favorites")
 .accessibilityLabel(marked ? "Remove from favorites":"Add to favorites")
 }.padding(.leading,8).padding(.trailing,4).frame(height:54).background(ivory.opacity(0.01)).contentShape(Rectangle())
 .choices(wide ? []:deeds(row)) // in full screen the row has keys for them
 }
 }.background(alignment:.topLeading){
 if let index=visible.firstIndex(where:{$0.src==current}){
 RoundedRectangle(cornerRadius:4).fill(LinearGradient(colors:[ivory.opacity(0.16),ivory.opacity(0.075)],startPoint:.leading,endPoint:.trailing))
 .frame(height:54).offset(y:CGFloat(index)*56)
 .animation(reduced ? nil:.timingCurve(0.22,0.76,0.26,1,duration:0.30),value:index)
 .allowsHitTesting(false)
 }
 }
 }
}
