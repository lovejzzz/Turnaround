import SwiftUI

// A link can stand for many things: a YouTube channel or a Spotify playlist. Then a sheet asks which of them to download.
struct Collection:Identifiable,Equatable{
 let url:String,spotify:Bool
 var id:String{url}
}
struct Choice:Decodable,Identifiable{
 let id:String,title:String,artist:String?,seconds:Double?,group:String?,blocked:String?
 var time:String{
 guard let seconds else{return ""}
 let s=Int(seconds.rounded());return s<3600 ? String(format:"%d:%02d",s/60,s%60):String(format:"%d:%02d:%02d",s/3600,s/60%60,s%60)
 }
}
/// Reads what is there. The rows come in while it is still reading.
final class Listing:ObservableObject{
 @Published private(set) var name=""
 @Published private(set) var rows=[Choice]()
 @Published private(set) var reading=true
 @Published private(set) var problem=""
 private(set) var songs=[String:Any]() // as the downloader wants them back
 private var input:Pipe?,closed=false
 private struct Line:Decodable{let name:String?,cover:String?,error:String?}
 private(set) var cover:String?
 func open(_ from:Collection){
 let proc=Process(),out=Pipe(),input=Pipe();self.input=input
 proc.executableURL=runtime
 proc.arguments=["-I","-u",Bundle.main.path(forResource:"listing",ofType:"py")!,from.spotify ? "playlist":"channel",from.url]
 proc.environment=Job.surroundings
 proc.standardInput=input;proc.standardOutput=out;proc.standardError=FileHandle.nullDevice
 do{try proc.run()}catch{reading=false;problem="Couldn’t read this link.";return}
 DispatchQueue.global(qos:.userInitiated).async{
 var rest=Data(),known=Set<String>()
 while true{
 let data=out.fileHandleForReading.availableData
 if data.isEmpty{break}
 rest.append(data)
 guard let end=rest.lastIndex(of:10) else{continue}
 let lines=rest[..<end].split(separator:10);rest=Data(rest[(end+1)...])
 var new=[Choice](),name:String?,cover:String?,wrong:String?,songs=[String:Any]()
 for line in lines{
 let line=Data(line)
 if let row=try? JSONDecoder().decode(Choice.self,from:line){
 guard known.insert(row.id).inserted else{continue}
 new.append(row)
 if let song=(try? JSONSerialization.jsonObject(with:line) as? [String:Any])?["song"]{songs[row.id]=song}
 }else if let line=try? JSONDecoder().decode(Line.self,from:line){name=line.name ?? name;cover=line.cover ?? cover;wrong=line.error ?? wrong}
 }
 DispatchQueue.main.async{
 guard !self.closed else{return}
 if let name{self.name=name}
 if let cover{self.cover=cover}
 if let wrong{self.problem=wrong}
 self.songs.merge(songs){$1}
 if !new.isEmpty{self.rows+=new}
 }
 }
 proc.waitUntilExit()
 DispatchQueue.main.async{
 guard !self.closed else{return}
 self.reading=false
 if self.rows.isEmpty && self.problem.isEmpty{self.problem=from.spotify ? "This playlist has no songs to download.":"This channel has no videos to download."}
 }
 }
 }
 func close(){closed=true;input?.fileHandleForWriting.closeFile();input=nil}
 /// What has been downloaded already. Videos carry their number in the name of the file; for songs the downloader keeps a note.
 static func owned(_ rows:[Choice],spotify:Bool,kind:String)->[String:String]{
 guard spotify else{
 let tail=try! NSRegularExpression(pattern:"^[^.].*\\[([A-Za-z0-9_-]{11})\\] - "+(kind.contains(".") ? NSRegularExpression.escapedPattern(for:kind)+"$":kind+"\\.(?!"+(kind=="audio" ? "mp3$|flac$|ogg$|wav$|":"")+"part$)[a-z0-9]+$"))
 var found=[String:String]()
 for root in Places.all{for album in (try? fm.contentsOfDirectory(atPath:root.path)) ?? []{
 for name in (try? fm.contentsOfDirectory(atPath:root.appendingPathComponent(album).path)) ?? []{
 if let hit=tail.firstMatch(in:name,range:NSRange(name.startIndex...,in:name)),!Library.isOut(root.appendingPathComponent(album+"/"+name)){let file=root.appendingPathComponent(album+"/"+name);found[String(name[Range(hit.range(at:1),in:name)!])]=Places.named(file) ?? file.path}
 }
 }}
 return found
 }
 let notes=fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches/local.tianxing.spotdlmac")
 return Dictionary(rows.map(\.id).compactMap{id->(String,String)? in
 guard let data=try? Data(contentsOf:notes.appendingPathComponent(id+"."+kind+".json")),let note=try? JSONSerialization.jsonObject(with:data) as? [Any],note.count==3,
 let path=note[0] as? String,let size=note[1] as? Int else{return nil}
 let file=Places.file(path)
 return (try? fm.attributesOfItem(atPath:file.path)[.size] as? Int)==size && !Library.isOut(file) ? (id,path):nil
 },uniquingKeysWith:{a,_ in a})
 }
}
/// Small pictures for the rows, asked for only when a row is on show.
private enum Covers{
 static let kept:NSCache<NSString,NSImage>={let c=NSCache<NSString,NSImage>();c.countLimit=400;return c}()
 static func find(_ id:String,spotify:Bool) async->NSImage?{
 if let have=kept.object(forKey:id as NSString){return have}
 do{
 try await Task.sleep(for:.milliseconds(spotify ? 220:90)) // not for what is only scrolled past
 var address="https://i.ytimg.com/vi/"+id+"/mqdefault.jpg"
 if spotify{
 let (data,_)=try await URLSession.shared.data(from:URL(string:"https://open.spotify.com/oembed?url=https://open.spotify.com/track/"+id)!)
 guard let link=(try JSONSerialization.jsonObject(with:data) as? [String:Any])?["thumbnail_url"] as? String,link.hasPrefix("https://") else{return nil}
 address=link
 }
 guard let url=URL(string:address) else{return nil}
 let (data,_)=try await URLSession.shared.data(from:url)
 guard let image=NSImage(data:data) else{return nil}
 kept.setObject(image,forKey:id as NSString);return image
 }catch{return nil}
 }
}
private struct Thumb:View{
 let id:String,spotify:Bool
 @State private var image:NSImage?
 var body:some View{
 ZStack{
 Color.white.opacity(0.07)
 if let image{Image(nsImage:image).resizable().scaledToFill()}
 else{Image(systemName:spotify ? "music.note":"film").font(.system(size:12)).foregroundStyle(.white.opacity(0.25))}
 }.frame(width:spotify ? 36:64,height:36).clipShape(RoundedRectangle(cornerRadius:3))
 .task(id:id){image=await Covers.find(id,spotify:spotify)}
 }
}
/// A check box that sits in the glass like the other instruments.
struct Tick:View{
 enum Mark{case on,off,some}
 let mark:Mark
 var side:CGFloat=16
 @Environment(\.caseID) private var skin
 var body:some View{
 let glow=CaseStyle(skin).glow
 ZStack{
 // let into the case or the glass; when it is on there is light in it
 RoundedRectangle(cornerRadius:3).fill(LinearGradient(colors:[Color(hex:0x080807),CaseStyle(skin).shade],startPoint:.topLeading,endPoint:.bottomTrailing))
 if mark != .off{RoundedRectangle(cornerRadius:2).fill(RadialGradient(colors:[glow.mixed(.white,0.34),glow,glow.mixed(.black,0.16)],center:UnitPoint(x:0.46,y:0.44),startRadius:0,endRadius:side*0.72)).padding(1.5)}
 RoundedRectangle(cornerRadius:3).strokeBorder(LinearGradient(colors:[CaseStyle(skin).sheen.opacity(0.24),CaseStyle(skin).sheen.opacity(0.5)],startPoint:.top,endPoint:.bottom),lineWidth:1)
 if mark != .off{Image(systemName:mark == .on ? "checkmark":"minus").font(.system(size:side*0.58,weight:.heavy)).foregroundStyle(Color(hex:0x1b1512))}
 }.frame(width:side,height:side)
 }
}
struct Chooser:View{
 let from:Collection,wide:Bool,job:Job
 let close:()->Void
 @StateObject private var list=Listing()
 @State private var off=Set<String>()  // everything is on until it is taken off
 @State private var owned=[String:String]()
 @State private var touched=false
 /// No taller than the window it hangs from: near the lower edge of the screen its buttons would be out of reach.
 @State private var room=(NSApp.windows.first{$0.title=="Turnaround"}?.contentView?.frame.height ?? 900)-32
 @AppStorage("quality") private var quality=1080
 @AppStorage("channelAudio") private var audio=false
 @AppStorage("format") private var format="flac"
 @AppStorage("youtubeFormat") private var sound=""
 @Environment(\.caseID) private var skin
 private var ivory:Color{CaseStyle(skin).text}
 private var kind:String{from.spotify ? format:Sound.kind(audio:audio,sound)}
 private func free(_ row:Choice)->Bool{row.blocked==nil && owned[row.id]==nil}
 private func mark(_ rows:[Choice])->Tick.Mark{
 let can=rows.filter(free),on=can.filter{!off.contains($0.id)}.count
 return on==0 ? .off:on==can.count ? .on:.some
 }
 private func flip(_ rows:[Choice]){
 touched=true
 let ids=rows.filter(free).map(\.id)
 if mark(rows) == .on{off.formUnion(ids)}else{off.subtract(ids)}
 }
 private func words(_ n:Int)->String{from.spotify ? (n==1 ? "Song":"Songs"):(n==1 ? "Video":"Videos")}
 private static let sizes=[(0,"Best"),(2160,"4K"),(1440,"1440p"),(1080,"1080p"),(720,"720p"),(480,"480p"),(360,"360p")]
 private func size(_ n:Int)->String{n==0 ? "Best available":"Up to "+(Self.sizes.first{$0.0==n}?.1 ?? "\(n)p")}
 private func total(_ rows:[Choice])->String{
 let m=Int((rows.compactMap(\.seconds).reduce(0,+)/60).rounded())
 return m<60 ? "\(m) min":(m/60).formatted()+" h \(m%60) min"
 }
 private func look(){owned=Listing.owned(list.rows,spotify:from.spotify,kind:kind)}
 var body:some View{
 let picked=list.rows.filter{free($0) && !off.contains($0.id)}
 // everything is here already: then there is only the playlist to make
 let gather=picked.isEmpty && !list.reading && list.rows.contains{owned[$0.id] != nil} && !list.rows.contains(where:free) && Playlists.shared.from(from.url)==nil
 let ready = gather || !picked.isEmpty && (!list.reading || touched) && !job.running
 VStack(alignment:.leading,spacing:11){
 VStack(alignment:.leading,spacing:3){
 Text(from.spotify ? "SPOTIFY PLAYLIST":"YOUTUBE CHANNEL").tracking(2).font(.system(size:10,weight:.bold,design:.monospaced)).engraved()
 Text(list.name.isEmpty ? (list.reading ? "Reading…":"Nothing found"):list.name).font(.system(size:20,weight:.bold)).lineLimit(1).truncationMode(.tail).engraved().help(list.name)
 }.padding(.horizontal,4)
 VStack(spacing:0){
 head(picked)
 Rectangle().fill(.white.opacity(0.1)).frame(height:1)
 if list.rows.isEmpty{empty}else{rows}
 }.foregroundStyle(ivory).glassPanel()
 options
 HStack(spacing:12){
 Button(action:close){Word("Cancel",cap:9).foregroundStyle(ivory).frame(width:96,height:40).background(LowFace().padding(2.5)).glassPanel().contentShape(Rectangle())}.buttonStyle(.plain).keyboardShortcut(.cancelAction)
 Button{go(picked)}label:{
 HStack{Image(systemName:gather ? "plus":"arrow.down.to.line");Word(gather ? "Make a Playlist":picked.isEmpty ? "Download":"Download "+picked.count.formatted()+" "+words(picked.count))}
 }.buttonStyle(MainKey(ready:ready)).keyboardShortcut(.defaultAction).disabled(!ready)
 }
 }
 .padding(16).frame(width:wide ? 660:470,height:min(wide ? 720:560,max(400,room)))
 .background(Plate(bottom:6)).padding(8).background(Color(hex:0x191715))
 .environment(\.colorScheme,.dark)
 .onAppear{list.open(from)}.onDisappear{list.close()}
 .onChange(of:list.rows.count){old,_ in if from.spotify || old==0{look()}}.onChange(of:kind){look()}
 }
 private func head(_ picked:[Choice])->some View{
 HStack(spacing:9){
 Button{flip(list.rows)}label:{
 HStack(spacing:9){
 Tick(mark:mark(list.rows))
 Text(list.rows.isEmpty ? "All":"All "+list.rows.count.formatted()+" "+words(list.rows.count).lowercased()).font(.system(size:12,weight:.semibold)).monospacedDigit()
 }.contentShape(Rectangle())
 }.buttonStyle(.plain).disabled(!list.rows.contains(where:free))
 .accessibilityRepresentation{Toggle("All",isOn:Binding(get:{mark(list.rows) == .on},set:{_ in flip(list.rows)}))}
 if list.reading{ProgressView().controlSize(.mini).padding(.leading,2)}
 Spacer()
 if !list.rows.isEmpty{Text(picked.count.formatted()+" selected · "+total(picked)).font(.system(size:11,design:.monospaced)).foregroundStyle(ivory.opacity(0.62))}
 }.padding(.horizontal,12).frame(height:36)
 }
 private var empty:some View{
 VStack(spacing:8){
 if list.reading{Text(from.spotify ? "Reading the playlist…":"Reading the channel…")}
 else{Image(systemName:"questionmark.folder").font(.system(size:22));Text(list.problem).multilineTextAlignment(.center)}
 }.font(.system(size:13,weight:.medium)).foregroundStyle(ivory.opacity(0.7)).padding(24).frame(maxWidth:.infinity,maxHeight:.infinity)
 }
 private var rows:some View{
 let groups:[(String,[Choice])]=["Videos","Live","Shorts"].map{name in (name,list.rows.filter{$0.group==name})}.filter{!$0.1.isEmpty}
 return ScrollView{
 LazyVStack(spacing:0,pinnedViews:.sectionHeaders){
 if groups.count<2{ForEach(list.rows){line($0)}}
 else{ForEach(groups,id:\.0){group in Section{ForEach(group.1){line($0)}}header:{title(group.0,group.1)}}}
 }
 }.frame(maxHeight:.infinity)
 }
 private func title(_ name:String,_ rows:[Choice])->some View{
 Button{flip(rows)}label:{
 HStack(spacing:9){Tick(mark:mark(rows));Text(name.uppercased()).tracking(1.5).font(.system(size:10,weight:.bold,design:.monospaced));Text("\(rows.count)").font(.system(size:10,design:.monospaced)).foregroundStyle(ivory.opacity(0.55));Spacer()}
 .padding(.horizontal,12).frame(height:30).background(CaseStyle(skin).shade.mixed(.black,0.25)).contentShape(Rectangle())
 }.buttonStyle(.plain).accessibilityRepresentation{Toggle(name,isOn:Binding(get:{mark(rows) == .on},set:{_ in flip(rows)}))}
 }
 private func line(_ row:Choice)->some View{
 let can=free(row),on=can && !off.contains(row.id)
 func turn(){touched=true;if on{off.insert(row.id)}else{off.remove(row.id)}}
 return Button(action:turn){
 HStack(spacing:10){
 Tick(mark:on ? .on:.off).opacity(can ? 1:0.3)
 Thumb(id:row.id,spotify:from.spotify).opacity(can ? 1:0.5)
 VStack(alignment:.leading,spacing:2){
 Text(row.title).font(.system(size:12.5,weight:.semibold)).lineLimit(row.artist==nil ? 2:1)
 if let artist=row.artist{Text(artist).font(.system(size:11)).foregroundStyle(ivory.opacity(0.6)).lineLimit(1)}
 }.opacity(on ? 1:can ? 0.6:0.42)
 Spacer(minLength:8)
 if let why=owned[row.id] != nil ? "In Library":row.blocked{Text(why).font(.system(size:11,weight:.medium)).foregroundStyle(ivory.opacity(0.6)).fixedSize()}
 Text(row.time).font(.system(size:11,design:.monospaced)).foregroundStyle(ivory.opacity(0.62)).fixedSize()
 }.padding(.horizontal,12).frame(height:48).contentShape(Rectangle())
 .overlay(alignment:.bottom){Rectangle().fill(.white.opacity(0.05)).frame(height:1)}
 }.buttonStyle(.plain).disabled(!can).help(row.title)
 .accessibilityRepresentation{Toggle(row.title,isOn:Binding(get:{on},set:{_ in turn()})).disabled(!can)}
 }
 private var options:some View{
 HStack(spacing:12){
 if from.spotify{
 Text("Format").font(.system(size:12,weight:.semibold)).engraved()
 DropKey(name:"Format",text:format.uppercased(),choices:Sound.formats.map{f in (f.uppercased(),format==f,{format=f})},width:108,height:32)
 Spacer()
 }else{
 Button{audio.toggle()}label:{HStack(spacing:9){Tick(mark:audio ? .on:.off);Text("Audio only").font(.system(size:12,weight:.semibold)).engraved()}.contentShape(Rectangle())}
 .buttonStyle(.plain).accessibilityRepresentation{Toggle("Audio only",isOn:$audio)}
 Spacer()
 HStack(spacing:12){
 Text(audio ? "Format":"Quality").font(.system(size:12,weight:.semibold)).fixedSize().engraved()
 if audio{DropKey(name:"Format",text:Sound.name(sound),choices:Sound.all.map{f in (Sound.name(f),sound==f,{sound=f})},width:148,height:32).help(Sound.help)}
 else{DropKey(name:"Quality",text:size(quality),choices:Self.sizes.map{s in (size(s.0),quality==s.0,{quality=s.0})},width:148,height:32)}
 }
 }
 }.padding(.horizontal,4)
 }
 private func go(_ picked:[Choice]){
 close()
 let batch=Batch(name:list.name.isEmpty ? (from.spotify ? "Playlist":"Channel"):list.name,link:from.url,picture:list.cover,order:list.rows.map(\.id),have:owned)
 if picked.isEmpty{Playlists.shared.begin(batch);job.link="";return}
 if from.spotify{job.fetch(picked,songs:list.songs,format:format,batch)}
 else{job.fetch(picked,kind:kind,quality:quality,batch)}
 }
}

// MARK: downloading what was chosen
extension Job{
 static var surroundings:[String:String]{
 var env=ProcessInfo.processInfo.environment
 env["PATH"]=(packed.map{$0.path+"/bin:"} ?? "")+"/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
 env["NO_COLOR"]="1";env["COLUMNS"]="220"
 return env
 }
 func fetch(_ rows:[Choice],kind:String,quality:Int,_ batch:Batch){
 collect(rows,"youtube",["--all",kind,String(quality)]+rows.map(\.id),paper:nil,batch){[weak self] in self?.fetch($0,kind:kind,quality:quality,batch)}
 }
 func fetch(_ rows:[Choice],songs:[String:Any],format:String,_ batch:Batch){
 again={[weak self] in self?.fetch(rows,songs:songs,format:format,batch)}
 // the downloader reads its own kind of list, so the playlist is not looked up again
 let paper=fm.temporaryDirectory.appendingPathComponent("Turnaround-"+UUID().uuidString+".spotdl")
 do{try JSONSerialization.data(withJSONObject:rows.compactMap{songs[$0.id]}).write(to:paper)}
 catch{self.error=true;status="Couldn’t start the download";detail=error.localizedDescription;return}
 collect(rows,"runner",[paper.path,format],paper:paper,batch){[weak self] in self?.fetch($0,songs:songs,format:format,batch)}
 }
 private func collect(_ rows:[Choice],_ script:String,_ args:[String],paper:URL?,_ batch:Batch,rest more:@escaping([Choice])->Void){
 again={more(rows)}
 guard !running,!rows.isEmpty,let (proc,out)=launch(script,args) else{if let paper{try? fm.removeItem(at:paper)};return}
 let titles=Dictionary(rows.map{($0.id,$0.title)},uniquingKeysWith:{a,_ in a}),n=rows.count,songs=paper != nil
 whole=true;step="";status=songs ? "Finding a match…":"Reading video info…"
 DispatchQueue.global().async{
 var rest=Data(),log=[String](),lost=[String](),got=0,missed=0,part=0.0,far=0.0,title="",halt="",phase="",item="",fine=Set<String>()
 while true{
 let data=out.fileHandleForReading.availableData
 if data.isEmpty{break}
 rest.append(data)
 guard let end=rest.lastIndex(of:10) else{continue}
 let lines=rest[..<end].split(separator:10).map{String(decoding:$0,as:UTF8.self)};rest=Data(rest[(end+1)...])
 var came=false
 for line in lines{
 if line.hasPrefix("@item "){item=String(line.dropFirst(6));title=titles[item] ?? "";part=0}
 else if line.hasPrefix("@song "){item=String(line.dropFirst(6));fine.insert(item)}
 else if line.hasPrefix("@part "){part=max(part,Double(line.dropFirst(6)) ?? 0)}
 else if line.hasPrefix("@local "){
 let name=String(line.dropFirst(7)),code=item
 Library.takeBack(Places.file(name));got+=1;part=0;came=true;if !songs{fine.insert(item)}
 DispatchQueue.main.async{Playlists.shared.arrive(name,as:code,batch)}
 }
 else if line.hasPrefix("@failed"){
 missed+=1;part=0
 let words=line.dropFirst(8).split(separator:" ",maxSplits:1).map(String.init)
 if words.count==2{lost.append((titles[words[0]] ?? words[0])+" — "+words[1])}
 }
 else if line.hasPrefix("@stop "){halt=String(line.dropFirst(6))}
 else if line.hasPrefix("@stage "){phase=String(line.dropFirst(7))}
 else{log.append(line);if log.count>240{log.removeFirst(80)}}
 }
 far=max(far,min(1,(Double(got+missed)+part)/Double(n)))
 let over=got+missed,moving=far>0
 let step=songs ? "\(over) of \(n) songs":"\(min(n,over+1)) of \(n) · "+title
 // several songs come at once, so there is no telling how far one is
 let message=moving ? String(format:"Downloading %.1f%%",far*100):songs && !phase.isEmpty && TapeProgress.percentage(phase)==nil && !phase.hasPrefix("WAIT") ? phase:nil
 DispatchQueue.main.async{
 if came{self.arrived+=1}
 guard !self.cancelling else{return}
 self.step=step;if let message{self.status=message}
 }
 }
 proc.waitUntilExit()
 if let paper{try? fm.removeItem(at:paper)}
 let code=proc.terminationStatus,all=got>=n || (songs && code==3)
 let report=lost.isEmpty ? log.joined(separator:"\n"):lost.joined(separator:"\n")
 let done=got,missing=rows.filter{!fine.contains($0.id)}
 DispatchQueue.main.async{
 self.running=false;self.control=nil;self.step=""
 if self.cancelling{self.cancelling=false;self.status=done==0 ? "":"Canceled · \(done) of \(n) downloaded";return}
 self.ready=done>0 || all;self.error = !all
 if !missing.isEmpty{self.again={more(missing)}} // what came in already is not asked for again
 switch halt{
 case "busy":self.status="\(done) of \(n) downloaded. YouTube wants a break, try the rest later."
 case "full":self.status="\(done) of \(n) downloaded. The disk is full."
 default:self.status=all ? "Download complete":done==0 ? "Download failed. Check your connection.":"\(done) downloaded, \(n-done) couldn’t be"
 }
 if all{self.sendOff()}else{self.detail=report.isEmpty ? "Nothing was downloaded.":report}
 }
 }
 }
}
