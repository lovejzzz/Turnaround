import SwiftUI
import AppKit
import UniformTypeIdentifiers

let fm = FileManager.default
/// Up to 1.55 the app and its library folder were called Spotider. The folder is renamed once, before anything looks into it,
/// and what the app keeps about each song follows. When both folders are there, or it cannot be moved, nothing is touched.
/// library.py picks the folder by the same rule.
let homeFolder:URL={
 let home=fm.homeDirectoryForCurrentUser,new=home.appendingPathComponent("Turnaround Library",isDirectory:true),old=home.appendingPathComponent("Spotider",isDirectory:true)
 func there(_ url:URL)->Bool{var dir:ObjCBool=false;return fm.fileExists(atPath:url.path,isDirectory:&dir) && dir.boolValue}
 if there(old){
 if there(new){return new}
 do{try fm.moveItem(at:old,to:new)}catch{return old}
 }
 let d=UserDefaults.standard,kept=Bundle.main.bundleIdentifier.flatMap{d.persistentDomain(forName:$0)} ?? [:]
 for home in Set([home.path,home.standardizedFileURL.path,home.resolvingSymlinksInPath().path]){
 let was=home+"/Spotider/",now=home+"/Turnaround Library/"
 for (key,value) in kept{
 for kind in ["practice.","tapeMarks."] where key.hasPrefix(kind+was){
 let moved=kind+now+key.dropFirst((kind+was).count)
 if d.object(forKey:moved)==nil{d.set(value,forKey:moved)}
 d.removeObject(forKey:key)
 }
 }
 if let last=kept["practiceFile"] as? String,last.hasPrefix(was){d.set(now+last.dropFirst(was.count),forKey:"practiceFile")}
 }
 return new
}()
/// The copy from a disk image brings its tools along; one built with install.sh uses those from Homebrew.
let packed:URL?={let u=Bundle.main.resourceURL?.appendingPathComponent("tools");return u.flatMap{fm.isExecutableFile(atPath:$0.path+"/bin/ffmpeg") ? $0:nil}}()
func tool(_ name:String)->URL{packed?.appendingPathComponent("bin/"+name) ?? URL(fileURLWithPath:"/opt/homebrew/bin/"+name)}
/// Python with the download tools: packed in the app, made by install.sh, or by the versions called Spotider.
let runtime:URL={
 if let packed{return packed.appendingPathComponent("python/bin/python3.13")}
 let all=["Turnaround","SpotDLMac"].map{fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/"+$0+"/runtime/bin/python")}
 return all.first{fm.isExecutableFile(atPath:$0.path)} ?? all[0]
}()
let green = Color(red:0.35,green:0.92,blue:0.69)
/// Finds addresses of these sites anywhere in a text, with or without https.
private struct Finder{
 let search:NSRegularExpression
 init(_ hosts:String){search=try! NSRegularExpression(pattern:"(?<![A-Za-z0-9.-])(?:https?://)?((?:"+hosts+")/[A-Za-z0-9/?=&%_.~:#@!$+,;*()|-]*)",options:.caseInsensitive)}
 func addresses(_ text:String)->[URLComponents]{
 search.matches(in:text,range:NSRange(text.startIndex...,in:text)).compactMap{hit in
 var s=String(text[Range(hit.range(at:1),in:text)!]);while let c=s.last,".,;:!)".contains(c){s.removeLast()}
 return URLComponents(string:"https://"+s)
 }
 }
}
private let youtubeSites=Finder("(?:(?:www|m|music)\\.)?youtube\\.com|youtu\\.be|www\\.youtube-nocookie\\.com"),spotifySite=Finder("open\\.spotify\\.com")
private let spotifyCode=try! NSRegularExpression(pattern:"spotify:(?:user:[^:\\s]+:)?(track|album|playlist):([A-Za-z0-9]{22})(?![A-Za-z0-9])")
func youtube(_ raw:String)->String?{
 for u in youtubeSites.addresses(raw){
 let parts=u.path.split(separator:"/").map(String.init)
 var id=""
 if u.host?.lowercased()=="youtu.be" {id=parts.first ?? ""}
 else if parts.first=="watch"{id=u.queryItems?.first(where:{$0.name=="v"})?.value ?? ""}
 else if parts.count>1 && ["shorts","embed","live","v"].contains(parts[0]){id=parts[1]}
 if id.range(of:"^[A-Za-z0-9_-]{11}$",options:.regularExpression) != nil{return "https://www.youtube.com/watch?v="+id}
 }
 return nil
}
func normal(_ string:String) -> String? {
 if let yt=youtube(string){return yt}
 for u in spotifySite.addresses(string){
 var parts=u.path.split(separator:"/").map(String.init)
 if parts.first?.hasPrefix("intl-")==true {parts.removeFirst()}
 if parts.count==2, ["track","album","playlist"].contains(parts[0]), parts[1].range(of:"^[A-Za-z0-9]{22}$",options:.regularExpression) != nil{return "https://open.spotify.com/"+parts.joined(separator:"/")}
 }
 guard let hit=spotifyCode.firstMatch(in:string,range:NSRange(string.startIndex...,in:string)) else{return nil}
 return "https://open.spotify.com/"+[1,2].map{String(string[Range(hit.range(at:$0),in:string)!])}.joined(separator:"/")
}
/// A link with many things behind it.
func collection(_ raw:String)->Collection?{
 if youtube(raw)==nil{
 for u in youtubeSites.addresses(raw) where u.host?.lowercased().hasSuffix("youtube.com")==true{
 var parts=u.percentEncodedPath.split(separator:"/").map(String.init)
 guard let first=parts.first else{continue}
 let named=["channel","c","user"].contains(first)
 guard first.hasPrefix("@") ? first.count>1:named && parts.count>1 else{continue}
 let base=parts.prefix(named ? 2:1).joined(separator:"/");parts.removeFirst(named ? 2:1)
 let tab=parts.first.flatMap{["videos","shorts","streams"].contains($0) ? "/"+$0:nil} ?? ""
 return Collection(url:"https://www.youtube.com/"+base+tab,spotify:false)
 }
 }
 guard let link=normal(raw),link.hasPrefix("https://open.spotify.com/playlist/") else{return nil}
 return Collection(url:link,spotify:true)
}
/// What goes into the link field: a bare address as it is, or the address out of a longer text.
func pasted()->String{
 let text=(NSPasteboard.general.string(forType:.string) ?? "").trimmingCharacters(in:.whitespacesAndNewlines)
 return text.contains(where:{$0.isWhitespace}) ? normal(text) ?? collection(text)?.url ?? text:text
}
class Job: ObservableObject {
 @Published var link=""{didSet{if !link.isEmpty && local != nil{local=nil;added=nil};foresee()}}
 let player=Player()
 @Published var videoURL:URL?
 var again:(()->Void)? // what went wrong, once more
 var landed:URL? // the file of the last download
 @Published var saved:URL? // downloaded, but not loaded because something is being practised
 var origin:(song:String,list:String)? // the song that was chosen, and the playlist it was chosen in
 @Published var typeLink=0 // asks for the keyboard in the link field
 @Published var finishedLink=""
 @Published var status=""
 @Published var running=false
 @Published var cancelling=false
 @Published var error=false
 @Published var ready=false
 @Published var detail=""
 @Published var local:URL?
 @Published var added:URL?
 @Published var adding=false
 @Published var step="" // which one of many is on its way
 @Published var arrived=0 // of many, each as it comes
 var whole=false // the last download was of many
 var canFormat:Bool{!running && normal(link) != nil}
 func playLocal(_ url:URL){
 guard Player.accepts(url) else{return}
 let source=url.standardizedFileURL.resolvingSymlinksInPath()
 if !running{
 link="";finishedLink="";videoURL=nil;saved=nil;ready=false;status="";detail="";error=false
 local=source
 added=Places.holds(source) && !Library.isOut(source) ? source:nil
 }
 player.loadFile(source)
 objectWillChange.send()
 }
 func chooseFile(){
 let panel=NSOpenPanel()
 panel.canChooseDirectories=false;panel.allowsMultipleSelection=false
 panel.allowedContentTypes=[.audio]+Player.formats.compactMap{UTType(filenameExtension:String($0))}
 panel.prompt="Open"
 let finish:(NSApplication.ModalResponse)->Void={ result in
 if result == .OK,let url=panel.url{self.playLocal(url)}
 }
 if let win=NSApp.keyWindow{panel.beginSheetModal(for:win,completionHandler:finish)}else{panel.begin(completionHandler:finish)}
 }
 func openPath(_ raw:String)->Bool{
 let text=raw.trimmingCharacters(in:.whitespacesAndNewlines)
 let file:URL?
 if text.hasPrefix("/") || text.hasPrefix("~/"){file=URL(fileURLWithPath:(text as NSString).expandingTildeInPath)}
 else if text.hasPrefix("file://"){file=URL(string:text)}
 else{return false}
 guard let file,Player.accepts(file) else{return false}
 playLocal(file);return true
 }
 func pasteFile()->Bool{
 let urls=NSPasteboard.general.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL]
 guard let url=urls?.first(where:Player.accepts) else{return openPath(pasted())}
 playLocal(url);return true
 }
 func addToLibrary(_ library:Library){
 guard let source=local,!adding,added==nil,!running else{return}
 adding=true;status="";error=false;whole=false
 again={[weak self,weak library] in if let library{self?.addToLibrary(library)}}
 DispatchQueue.global(qos:.userInitiated).async{
 let process=Process(),out=Pipe()
 process.executableURL=runtime
 process.arguments=["-I",Bundle.main.path(forResource:"library",ofType:"py")!,"--import",source.path,folder.path]
 process.standardOutput=out
 let result:URL?={
 do{
 try process.run()
 let data=out.fileHandleForReading.readDataToEndOfFile()
 process.waitUntilExit()
 guard process.terminationStatus==0,let path=String(data:data,encoding:.utf8),path.hasSuffix("\n") else{return nil}
 return URL(fileURLWithPath:String(path.dropLast()))
 }catch{return nil}
 }()
 DispatchQueue.main.async{
 self.adding=false
 if let result{Library.takeBack(result);library.refresh()}
 guard self.local==source else{return}
 self.added=result
 if result==nil{self.error=true;self.status="Couldn’t add this file. Check the audio and available space."}
 }
 }
 }
 var control:Pipe?
 func stop(){cancelling=true;status="Canceling…";control?.fileHandleForWriting.closeFile()}
 /// The song or video in the link field is looked up before anybody presses Download. It waits ten minutes at most.
 private struct Ahead{let link:String,proc:Process,input:Pipe,out:Pipe}
 private var ahead:Ahead?,looking:DispatchWorkItem?,soon=""
 private func foresee(){
 let want=running ? "":normal(link).flatMap{$0.contains("/track/") || youtube($0) != nil ? $0:nil} ?? ""
 guard want != soon else{return}
 giveUp();soon=want
 guard !want.isEmpty else{return}
 let work=DispatchWorkItem{[weak self] in
 guard let self,self.soon==want,!self.running else{return}
 let proc=Process(),input=Pipe(),out=Pipe()
 proc.executableURL=runtime;proc.arguments=["-I","-u",Bundle.main.path(forResource:youtube(want)==nil ? "runner":"youtube",ofType:"py")!,want,"-"]
 proc.environment=Job.surroundings;proc.standardInput=input;proc.standardOutput=out;proc.standardError=out
 _=fcntl(input.fileHandleForWriting.fileDescriptor,F_SETNOSIGPIPE,1)
 guard (try? proc.run()) != nil else{return}
 self.ahead=Ahead(link:want,proc:proc,input:input,out:out)
 let end=DispatchWorkItem{[weak self] in self?.giveUp()}
 self.looking=end;DispatchQueue.main.asyncAfter(deadline:.now()+600,execute:end)
 }
 looking=work;DispatchQueue.main.asyncAfter(deadline:.now()+0.4,execute:work)
 }
 private func giveUp(){
 looking?.cancel();looking=nil;soon=""
 try? ahead?.input.fileHandleForWriting.close();ahead=nil
 }
 /// The one that is ready, told what is wanted and where.
 private func takeUp(_ url:String,_ format:String)->(Process,Pipe)?{
 guard let found=ahead,found.link==url,found.proc.isRunning,(try? fm.createDirectory(at:folder,withIntermediateDirectories:true)) != nil,
 var line=try? JSONSerialization.data(withJSONObject:["format":format,"folder":folder.path]) else{giveUp();return nil}
 line.append(10)
 guard (try? found.input.fileHandleForWriting.write(contentsOf:line)) != nil else{giveUp();return nil}
 ahead=nil;giveUp()
 control=found.input;running=true;Update.refreshNowAndThen()
 return (found.proc,found.out)
 }
 func launch(_ script:String,_ args:[String])->(Process,Pipe)?{
 giveUp()
 finishedLink="";videoURL=nil;saved=nil;ready=false;detail="";error=false
 let proc=Process(), input=Pipe(), out=Pipe()
 proc.executableURL=runtime
 proc.arguments=["-I","-u",Bundle.main.path(forResource:script,ofType:"py")!]+args
 proc.currentDirectoryURL=folder
 proc.environment=Job.surroundings;proc.standardInput=input;proc.standardOutput=out;proc.standardError=out
 do{try fm.createDirectory(at:folder,withIntermediateDirectories:true);try proc.run()}
 catch{self.error=true;status="Couldn’t start the download";detail=error.localizedDescription;return nil}
 control=input;running=true;Update.refreshNowAndThen()
 return (proc,out)
 }
 /// The song that came in, or the folder when there were many.
 func reveal(){
 if !whole,let landed,fm.fileExists(atPath:landed.path){NSWorkspace.shared.activateFileViewerSelecting([landed])}else{Places.show()}
 }
 /// What was told about the last download has been read.
 func dismiss(){finishedLink="";videoURL=nil;saved=nil;ready=false;status="";detail="";error=false}
 /// All is well: the link leaves the field.
 func sendOff(){
 let previous=link
 link=""
 if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion{
 finishedLink=previous
 DispatchQueue.main.asyncAfter(deadline:.now()+0.45){[weak self] in
 if self?.finishedLink==previous{self?.finishedLink=""}
 }
 }
 }
 func start(_ format:String){
 guard !running else{return}
 finishedLink="";videoURL=nil;saved=nil;ready=false;detail="";error=false
 again=nil;whole=false
 guard let url=normal(link) else{status="Paste a valid Spotify or YouTube link";error=true;return}
 again={[weak self] in self?.start(format)}
 guard let (proc,out)=takeUp(url,format) ?? launch(youtube(link)==nil ? "runner":"youtube",[url,format]) else{return}
 status="Reading the link…"
 DispatchQueue.global().async {
 var log="",n=0,rest=""
 while true {
 let data=out.fileHandleForReading.availableData
 if data.isEmpty {break}
 let chunk=String(decoding:data,as:UTF8.self)
 log=String((log+chunk).suffix(16000))
 let lines=(rest+chunk).components(separatedBy:"\n");rest=lines.last!
 for line in lines.dropLast() where line.hasPrefix("@local "){Library.takeBack(Places.file(String(line.dropFirst(7))))}
 n+=chunk.components(separatedBy:"Downloaded \"").count-1
 let phase=log.components(separatedBy:"\n").dropLast().last(where:{$0.hasPrefix("@stage ")}).map{String($0.dropFirst(7))}
 let message=n>0 && phase.flatMap(TapeProgress.percentage)==nil ? "Downloaded \(n) so far, processing…" : phase ?? "Reading track info…"
 DispatchQueue.main.async {if !self.cancelling {self.status=message}}
 }
 proc.waitUntilExit()
 let report=log
 DispatchQueue.main.async {
 let code=proc.terminationStatus
 self.running=false;self.control=nil
 if self.cancelling {self.status="";self.cancelling=false;return}
 self.ready=[0,2,3].contains(code);self.landed=nil
 if self.ready,let name=report.components(separatedBy:"@local ").dropFirst().last?.components(separatedBy:"\n").first {
 self.landed=Places.file(name)
 if format=="video"{self.videoURL=Places.file(name)}
 if self.player.idle{self.player.load(name)}
 else{self.saved=Places.file(name).standardizedFileURL.resolvingSymlinksInPath()}
 }
 self.error=code != 0 && code != 3
 self.status=[0:"Download complete",2:"Some songs couldn’t be downloaded",3:"Already in your library, skipped"][Int(code)] ?? "Download failed. Check your connection."
 if self.ready && !self.error{self.sendOff()}
 if self.error {self.detail=report.isEmpty ? "No audio file was created.":report}
 }
 }
 }
}
struct Cover:View {
 let green:Color
 @AppStorage("mark") var classic=3
 @AppStorage("noirMark") var modern=6
 @AppStorage("noir") var noir=true
 @State var page=true
 var words=true
 var mark:Int{noir ? modern+10 : classic}
 @State var choosing=false
 func icon(_ index:Int)->some View{
 let src=Bundle.main.url(forResource:String(index),withExtension:"png",subdirectory:"marks")
 return Image(nsImage:src.flatMap{NSImage(contentsOf:$0)} ?? NSImage()).resizable().scaledToFit()
 }
 @MainActor static func picture()->CGImage?{let r=ImageRenderer(content:Cover(green:.white,page:true).environment(\.colorScheme,.dark));r.scale=2;return r.cgImage}
 var body:some View{
 HStack(spacing:12){
 Button{page=noir;choosing=true}label:{icon(mark).frame(width:56,height:56)}.buttonStyle(.plain).help("Choose a Turnaround logo").accessibilityLabel("Choose a Turnaround logo").popover(isPresented:$choosing){
 VStack(alignment:.leading,spacing:14){
 SlotSwitch(name:"Series",choices:[(true,"Midnight Theater"),(false,"Classic Vinyl")],value:$page,width:360,height:34)
 LazyVGrid(columns:Array(repeating:GridItem(.fixed(64)),count:5),spacing:10){
 ForEach(0..<10,id:\.self){i in
 Button{if page{modern=i}else{classic=i};noir=page;choosing=false}label:{
 VStack(spacing:4){icon(page ? i+10:i).frame(width:48,height:48);Text(String(format:"%02d",i+1)).monospacedDigit().foregroundStyle((page ? i+10:i)==mark ? green:.white)}.frame(width:62,height:76).background(.white.opacity((page ? i+10:i)==mark ? 0.14:0.04),in:RoundedRectangle(cornerRadius:10))
 }.buttonStyle(.plain)
 }
 }
 }.padding(18).background(Color(hex:page ? 0x101d23:0x281b15)).environment(\.colorScheme,.dark)
 }
 if words{VStack(alignment:.leading,spacing:2){
 if noir{
 Text("TURNAROUND").font(.system(size:26,weight:.black)).tracking(-1.1).lineLimit(1).fixedSize().foregroundStyle(Color(hex:0xffeedb))
 }else{
 Text("Turnaround").font(.system(size:25,weight:.bold)).lineLimit(1).fixedSize()
 }
 }}
 }.frame(height:56)
 }
}
struct Preview:View{
 @Environment(\.accessibilityReduceMotion) private var reduced
 let compact:Bool
 let limit:CGFloat
 var side:CGFloat{compact ? 34:48}
 let link:String
 @State private var title=""
 @State private var artwork:NSImage?
 var body:some View{
 HStack(spacing:compact ? 9:12){
 if let artwork{
 Image(nsImage:artwork).resizable().scaledToFill().frame(width:youtube(link)==nil ? side:side*1.75,height:side).clipShape(RoundedRectangle(cornerRadius:4))
 }else{Image(systemName:"music.note").frame(width:side,height:side).background(.white.opacity(0.08))}
 VStack(alignment:.leading,spacing:compact ? 1:3){
 Text(youtube(link)==nil ? "Spotify":"YouTube").font(.caption).foregroundStyle(.secondary)
 Text(title.isEmpty ? "Loading title…" : title).contentTransition(.opacity).lineLimit(compact ? 1:2).font(.headline).help(title)
 }
 }
 .padding(.leading,compact ? 3:5)
 .padding(.trailing,compact ? 40:56)
 .frame(height:compact ? 40:58)
 .background{
 LinearGradient(stops:[
 .init(color:.black.opacity(0.76),location:0),
 .init(color:.black.opacity(0.64),location:0.47),
 .init(color:.black.opacity(0.46),location:0.71),
 .init(color:.clear,location:1)
 ],startPoint:.leading,endPoint:.trailing)
 .clipShape(RoundedRectangle(cornerRadius:4))
 }
 .frame(maxWidth:limit,alignment:.leading)
 .animation(reduced ? nil:.easeOut(duration:0.22),value:artwork)
 .animation(reduced ? nil:.easeOut(duration:0.18),value:title)
 .task(id:normal(link)){
 title="";artwork=nil
 guard let clean=normal(link) else{return}
 let endpoint=youtube(link)==nil ? "https://open.spotify.com/oembed?url=" : "https://www.youtube.com/oembed?format=json&url="
 guard let url=URL(string:endpoint+clean) else{return}
 do{
 try await Task.sleep(for:.milliseconds(180))
 let (data,_)=try await URLSession.shared.data(from:url)
 let json=try JSONSerialization.jsonObject(with:data) as? [String:Any]
 try Task.checkCancellation()
 title=json?["title"] as? String ?? ""
 if let str=json?["thumbnail_url"] as? String,let u=URL(string:str),u.scheme=="https"{
 let (bytes,_)=try await URLSession.shared.data(from:u)
 try Task.checkCancellation()
 artwork=NSImage(data:bytes)
 }
 }catch{if !Task.isCancelled && title.isEmpty{title="Title unavailable"}}
 }
 }
}
let titles=[1:"Moth Gramophone",2:"Static Conductor",3:"Spiral Keys",5:"Jellyfish Ballroom",6:"Deep Sea Call",7:"Forest Piano",12:"Brass Raven",13:"Deep Sea Organ",14:"Solo Between Lips",16:"Mantis Cello",20:"Metronome Lighthouse",21:"Dandelion Microphones"]
let films:[Int:NSImage]=Dictionary(uniqueKeysWithValues:playlist.compactMap{ id in
 guard let url=Bundle.main.url(forResource:String(id),withExtension:"png",subdirectory:"scenes"),let image=NSImage(contentsOf:url) else{return nil}
 return (id,image)
})
struct Gallery:View{
 @Binding var playing:Int?
 func setAuto(_ on:Bool){
 if on{excluded=0}else if let playing{film=playing}
 cycling=on
 }
 func choose(_ id:Int){
 if !cycling{film=id;return}
 let mask=excluded ^ (1 << id)
 if rotation(mask).isEmpty{film=id;cycling=false;excluded=0}
 else{excluded=mask}
 }
 @AppStorage("film") var film=0
 @AppStorage("cycling") var cycling=true
 @AppStorage("excludedCovers") var excluded=0
 @AppStorage("caseHardware") private var skin=3
 var body:some View{
 let style=CaseStyle(skin)
 return VStack(alignment:.leading,spacing:12){
 HStack{Text("Choose a Banner").font(.headline).foregroundStyle(style.text);Spacer()
 Button{setAuto(!cycling)}label:{Word("AUTOPLAY").fixedSize()}
 .buttonStyle(LitKey(on:cycling,skin:skin,height:22)).accessibilityLabel("Autoplay").accessibilityValue(cycling ? "On":"Off").accessibilityAddTraits(.isToggle)
 }.frame(width:444)
 LazyVGrid(columns:Array(repeating:GridItem(.fixed(144),spacing:6),count:3),spacing:7){
 ForEach(playlist,id:\.self){i in
 let selected=cycling ? rotation(excluded).contains(i):i==validFilm(film)
 Button{choose(i)}label:{
 Image(nsImage:films[i] ?? NSImage()).resizable().scaledToFill().frame(width:144,height:48)
 .clipShape(RoundedRectangle(cornerRadius:4)).overlay(GlassEdge())
 .overlay(RoundedRectangle(cornerRadius:4).strokeBorder(selected ? style.glow:.clear,lineWidth:2))
 }.buttonStyle(.plain).accessibilityLabel(titles[i] ?? "Animated banner").accessibilityAddTraits(selected ? .isSelected:[])
 }
 }
 }.padding(16).background(LinearGradient(colors:[Color(hex:0x11100e),style.shade],startPoint:.topLeading,endPoint:.bottomTrailing).padding(-40)).environment(\.caseID,style.id).environment(\.colorScheme,.dark)
 }
}

struct CompletionFade:ViewModifier{
 @State private var visible=true
 func body(content:Content)->some View{
 content.opacity(visible ? 1:0).accessibilityHidden(true)
 .onAppear{withAnimation(.easeOut(duration:0.28).delay(0.12)){visible=false}}
 }
}
struct TapeProgress:View{
 let status:String
 var caption="",size:CGFloat=14,lead:CGFloat=42
 @AppStorage("caseHardware") private var skin=3
 static func percentage(_ message:String)->Double?{
 guard message.hasPrefix("Downloading "),message.hasSuffix("%"),let value=Double(message.dropFirst("Downloading ".count).dropLast()),value.isFinite else{return nil}
 return min(100,max(0,value))
 }
 /// Width of the message in front of the wave, which stays dim that far.
 private var room:CGFloat{
 let text=status.hasPrefix("WAIT ") ? "Waiting for the source · about 000 s":caption
 return lead+4+(text as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:size,weight:.medium)]).width
 }
 @State private var began=Date.now // the light comes in from the left each time there is nothing to measure
 @State private var reached=0.0 // while it waits for the next part the tape stays where it is
 var body:some View{
 let pct=Self.percentage(status)
 let finishing=["Converting","Adding","Merging","Finishing","Downloaded"].contains{status.hasPrefix($0)}
 TimelineView(.animation(minimumInterval:1.0/30,paused:pct != nil)){time in
 let scan=max(0,time.date.timeIntervalSince(began)).truncatingRemainder(dividingBy:2.6)/2.6
 TapeWave(fill:(pct ?? (finishing ? 100:reached))/100,scan:scan,lit:pct==nil ? 1:0,quiet:caption.isEmpty ? 0:room,tail:caption.isEmpty ? 0:pct==nil ? 4:66,glow:CaseStyle(skin).glow)
 .animation(.linear(duration:0.5),value:pct).animation(.easeOut(duration:0.3),value:finishing) // reports come about twice a second: one glide runs into the next
 }
 .onChange(of:pct){old,new in if let new{reached=new}else if old != nil{began = .now}}
 }
}
/// A tape that fills from the left. While there is nothing to measure a light runs along it.
struct TapeWave:View,Animatable{
 var fill:Double
 var scan:Double?
 var lit=1.0 // how strong the light is
 let quiet:CGFloat
 var tail:CGFloat=0 // the same at the other end
 let glow:Color
 var animatableData:AnimatablePair<Double,Double>{get{.init(fill,lit)}set{fill=newValue.first;lit=newValue.second}}
 var body:some View{
 Canvas{ctx,size in
 let end=size.width*fill
 if end>0{
 ctx.fill(Path(CGRect(x:0,y:0,width:end,height:size.height)),with:.linearGradient(Gradient(colors:[glow.opacity(0.2),glow.opacity(0.4)]),startPoint:.zero,endPoint:CGPoint(x:end,y:0)))
 ctx.fill(Path(CGRect(x:0,y:0,width:end,height:size.height*0.45)),with:.color(.white.opacity(0.07)))
 if fill<1{
 ctx.fill(Path(CGRect(x:max(0,end-16),y:0,width:min(16,end),height:size.height)),with:.linearGradient(Gradient(colors:[glow.opacity(0),glow.opacity(0.5)]),startPoint:CGPoint(x:end-16,y:0),endPoint:CGPoint(x:end,y:0)))
 ctx.fill(Path(CGRect(x:end-1.5,y:0,width:1.5,height:size.height)),with:.color(ivory))
 }
 }
 let count=Int(size.width/2)
 guard count>0 else{return}
 for j in 0..<count{
 let b=Double(j),x=b/Double(count)
 let ht=2+min(1.8,size.height/24)*abs(sin(b*0.073)+cos(b*0.2))*abs(sin(b*3.75))*8
 var light=0.0
 if let scan{light=lit*max(0,1-abs(x-(scan*1.4-0.2))*5)}
 let clear=min(1,max(fill>0 ? 0.35:0.17,(b*2-quiet)/80))*(tail>0 ? min(1,max(0.12,(size.width-tail-b*2)/60)):1) // dim behind the writing
 ctx.fill(Path(CGRect(x:b*2,y:(size.height-ht)/2,width:1.25,height:ht)),with:.color(ivory.opacity((0.13+light*(fill>0 ? 0.4:0.78))*clear)))
 }
 }
 .allowsHitTesting(false).accessibilityHidden(true)
 }
}

/// What the sound of a YouTube video is saved as.
enum Sound{
 static let formats=["flac","mp3","m4a","opus","ogg","wav"]
 static let all=[""]+formats
 static func name(_ f:String)->String{formats.contains(f) ? f.uppercased():"Original"}
 static func kind(audio:Bool,_ f:String)->String{!audio ? "video":formats.contains(f) ? "audio."+f:"audio"}
 static let help="Original keeps the sound exactly as YouTube has it, as Opus or M4A. The others are made from it: no better, but they open in more places."
}
// Keep the same three views alive as they move between the two arrangements.
struct ConsoleFrames {
 let source,library,deck:CGRect
 init(size:CGSize,compact:CGSize,progress:CGFloat){
 let w=size.width,h=size.height
 let cw=min(w,compact.width),ch=min(h,compact.height)
 // Reserve the bezel, deck and one usable library row before sizing the artwork.
 let inset:CGFloat=8, gap:CGFloat=7, playerHeight:CGFloat=198, minimumShelf:CGFloat=112
 let budget=ch-2*inset-2*gap-playerHeight-minimumShelf
 let ideal=(cw-40)/3+128
 let topHeight=max(1,min(budget,ideal))
 let deckY=inset+topHeight+gap
 let libraryY=deckY+playerHeight+gap
 let left=min((w-38)*0.56,max(480,(h-555)*3))
 let panelHeight=min(max(181,h-472),(left-24)/3+138)
 func mix(_ a:CGRect,_ b:CGRect)->CGRect{
 func v(_ x:CGFloat,_ y:CGFloat)->CGFloat{x+(y-x)*progress}
 return CGRect(x:v(a.minX,b.minX),y:v(a.minY,b.minY),width:v(a.width,b.width),height:v(a.height,b.height))
 }
 source=mix(CGRect(x:inset,y:inset,width:cw-2*inset,height:topHeight),CGRect(x:14,y:14,width:left,height:panelHeight))
 var shelf=mix(CGRect(x:inset,y:libraryY,width:cw-2*inset,height:max(0,ch-libraryY-inset)),CGRect(x:left+24,y:14,width:w-38-left,height:panelHeight))
 // Move the library sideways first so its header clears the deck.
 let bend=progress*(1-progress)
 shelf.origin.x += (left+16)*bend
 shelf.origin.y += (libraryY-14)*bend
 library=shelf
 deck=mix(CGRect(x:inset,y:deckY,width:cw-2*inset,height:playerHeight),CGRect(x:14,y:24+panelHeight,width:w-28,height:max(355,h-panelHeight-38)))
 }
}
struct ConsoleLayout<Source:View,CollectionView:View>:View{
 let expanded:Bool
 let size:CGSize
 let source:(CGFloat,CGFloat,CGFloat)->Source
 let library:CollectionView
 let player:Player
 var body:some View{
 let phase:CGFloat=expanded ? 1:0
 let frames=ConsoleFrames(size:size,compact:size,progress:phase)
 let top=frames.source,deck=frames.deck,list=frames.library
 ZStack(alignment:.topLeading){
 library.frame(width:list.width,height:list.height,alignment:.top)
 .offset(x:list.minX,y:list.minY)
 source(top.width,phase,top.height)
 .frame(width:top.width,height:top.height)
 .clipShape(RoundedRectangle(cornerRadius:6))
 .background(Plate()).part("source")
 .offset(x:top.minX,y:top.minY)
 Deck(player:player,style:1,wide:expanded,phase:phase,available:deck.width)
 .frame(width:deck.width,height:deck.height,alignment:.top)
 .background(Plate(lie:.deck)).clipShape(RoundedRectangle(cornerRadius:6)).part("deck")
 .shadow(color:.black.opacity(0.6),radius:2,y:2)
 .offset(x:deck.minX,y:deck.minY)
 }
 .frame(width:size.width,height:size.height,alignment:.topLeading)
 }
}

struct CoverLanding:View{
 let origin:CGPoint
 let target:CGRect
 let artwork:NSImage?
 @State private var landed=false
 var body:some View{
 let place=Look.now.cover(in:target)
 let side=landed ? place.0.size:CGSize(width:78,height:78)
 ZStack{
 if let artwork{Image(nsImage:artwork).resizable().scaledToFill()}
 else{Color(hex:0xb13b22);Image(systemName:"music.note").foregroundStyle(ivory)}
 }.frame(width:side.width,height:side.height)
 .clipShape(RoundedRectangle(cornerRadius:landed ? place.1:6))
 .shadow(color:.black.opacity(0.6),radius:landed ? 0:8,y:3)
 .position(landed ? CGPoint(x:place.0.midX,y:place.0.midY):origin)
 .animation(.easeOut(duration:0.12).delay(0.31)){view in view.opacity(landed ? 0:1)}
 .onAppear{withAnimation(.timingCurve(0.22,0.68,0.3,1,duration:0.43)){landed=true}}
 }
}
/// Breathes while the app sleeps. The window server runs the animation, so the app itself has nothing to do.
private struct SleepLamp:NSViewRepresentable{
 let still:Bool
 final class Lamp:NSView{
 var still=false
 override func viewDidMoveToWindow(){
 super.viewDidMoveToWindow();wantsLayer=true
 guard window != nil,let layer else{return}
 let c=NSColor(fire).cgColor
 layer.masksToBounds=false;layer.cornerRadius=3.5;layer.backgroundColor=c
 layer.shadowColor=c;layer.shadowRadius=6;layer.shadowOffset = .zero;layer.shadowOpacity=1;layer.shadowPath=CGPath(ellipseIn:CGRect(x:0,y:0,width:7,height:7),transform:nil)
 layer.opacity=0.6
 guard !still else{return}
 let a=CABasicAnimation(keyPath:"opacity");a.fromValue=0.2;a.toValue=0.92;a.duration=2.1;a.autoreverses=true;a.repeatCount = .infinity
 a.timingFunction=CAMediaTimingFunction(name:.easeInEaseOut);layer.add(a,forKey:"breath")
 }
 }
 func makeNSView(context:Context)->Lamp{let v=Lamp();v.still=still;return v}
 func updateNSView(_ v:Lamp,context:Context){}
}
struct PowerLights:ViewModifier{
 let player:Player
 let busy:Bool
 @State private var warmed=false
 @State private var asleep=false
 @State private var active=false
 @State private var monitor:Any?
 @State private var touched=ProcessInfo.processInfo.systemUptime
 @Environment(\.accessibilityReduceMotion) var reduce
 func wake(){touched=ProcessInfo.processInfo.systemUptime;asleep=false}
 func body(content:Content)->some View{
 content.overlay{
 ZStack{
 Color.black.opacity(asleep ? 0.81:0).animation(reduce ? nil:.easeOut(duration:asleep ? 1.7:0.18),value:asleep)
 if asleep{
 SleepLamp(still:reduce).frame(width:7,height:7).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.bottomTrailing).padding(24)
 }
 if !reduce{
 LinearGradient(colors:[.black,.black.opacity(0.88),.black.opacity(0.69)],startPoint:.top,endPoint:.bottom)
 .opacity(warmed ? 0:1).animation(.easeOut(duration:0.86),value:warmed)
 Circle().fill(fire).frame(width:7,height:7).shadow(color:.orange,radius:7)
 .opacity(warmed ? 0:1).animation(.easeOut(duration:0.4).delay(0.34),value:warmed)
 }
 }.allowsHitTesting(false)
 }
 .onAppear{
 warmed=true;wake()
 if monitor==nil{monitor=NSEvent.addLocalMonitorForEvents(matching:[.mouseMoved,.leftMouseDown,.rightMouseDown,.keyDown,.scrollWheel,.leftMouseDragged,.magnify]){event in
 if asleep || ProcessInfo.processInfo.systemUptime-touched>1{wake()}
 return event
 }}
 }
 .onDisappear{if let monitor{NSEvent.removeMonitor(monitor);self.monitor=nil}}
 .onReceive(player.$isPlaying.removeDuplicates()){playing in if active != playing{active=playing;wake()}}
 .onChange(of:busy){wake()}
 .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in wake()}
 .onReceive(Timer.publish(every:2,on:.main,in:.common).autoconnect()){_ in
 if !active && !busy && !asleep && ProcessInfo.processInfo.systemUptime-touched>=120{asleep=true}
 }
 }
}
struct Panel:View {
 @State private var downloadHovered=false
 @FocusState private var linking:Bool
 @AppStorage("caseHardware") private var skin=3
 private var ivory:Color{CaseStyle(skin).text}
 @State private var targeted=false
 @State private var dropID=UUID()
 @State private var pending:UUID?
 @State private var landing:CGPoint?
 @State private var release=CGPoint.zero
 func land(_ id:UUID){
 guard id==job.player.ticket,id==pending else{return}
 pending=nil
 guard !reduceMotion else{return}
 landing=release
 let request=dropID
 DispatchQueue.main.asyncAfter(deadline:.now()+0.46){if request==dropID{landing=nil}}
 }
 @AppStorage("film") var film=0
 @AppStorage("cycling") var cycling=true
 @AppStorage("excludedCovers") var excluded=0
 @State var playingFilm:Int?
 @State private var filmCue=0
 @State private var song:URL? // the panel does not watch the player, so it is told which song is on
 @State var gallery=false
 @ObservedObject var job:Job
 @AppStorage("format") var format="flac"
 @State var show=false
 @State var mode="video"
 @AppStorage("youtubeFormat") var sound="" // empty: the sound as YouTube has it
 @AppStorage("noir") var noir=true
 let style=1
 var done:Bool{job.ready && !job.error && !job.running}
 @State private var choosing:Collection?
 private var many:Collection?{collection(job.link)}
 private func download(){if let many{linking=false;choosing=many}else{job.start(yt ? Sound.kind(audio:mode=="audio",sound):format)}}
 var yt:Bool{youtube(job.link) != nil}
 var green:Color{ivory}
 @State private var fileTarget=false
 /// Something to tell in place of the link: done, or what went wrong. A click brings the link back.
 private var notice:Bool{!job.running && !job.status.isEmpty}
 private func dismiss(){job.dismiss();DispatchQueue.main.async{linking=true}}
 func sourceField(_ progress:CGFloat,_ height:CGFloat)->some View{
 let told=job.running || notice
 return HStack(spacing:10){
 Image(systemName:notice ? (job.error ? "exclamationmark.triangle":done ? "checkmark":"info.circle"):job.running ? "arrow.down":job.local.map{Film.formats.contains($0.pathExtension.lowercased()) ? "film":"music.note"} ?? "link").frame(width:20+4*progress).foregroundStyle(notice && job.error ? .orange:ivory).allowsHitTesting(false).part("linkicon")
 ZStack(alignment:.leading){
 TextField(job.local?.lastPathComponent ?? "Paste a link or drop a file",text:$job.link)
 .textFieldStyle(.plain).focused($linking).onChange(of:job.typeLink){DispatchQueue.main.async{linking=true}}
 .onSubmit{if !told && !job.openPath(job.link) && (job.canFormat || many != nil){download()}}
 .disabled(told).opacity(told ? 0:1).accessibilityHidden(told)
 if job.running{running}
 else if notice{Text(job.status).lineLimit(1).truncationMode(.tail).foregroundStyle(job.error ? .orange:ivory)}
 }.allowsHitTesting(!notice).part("linktext")
 if notice{
 if done,let fresh=job.saved{Button{job.dismiss();job.player.loadFile(fresh)}label:{Word("Play")}.buttonStyle(LowKey(side:9,height:min(25,height-10))).help("Play the new download. The song you are practicing keeps its speed, loop and marks.").part("fresh")}
 if done,let url=job.videoURL{Button{NSWorkspace.shared.open(url)}label:{Word("Open Video")}.buttonStyle(LowKey(side:9,height:min(25,height-10))).fixedSize().part("video")}
 if !job.detail.isEmpty{Button{show=true}label:{Word("Details").fixedSize()}.buttonStyle(LowKey(side:9,height:min(25,height-10))).popover(isPresented:$show){ScrollView{Text(job.detail).font(.system(size:11,design:.monospaced)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}.padding().frame(width:440,height:240).foregroundStyle(ivory).background(LinearGradient(colors:[Color(hex:0x11100e),CaseStyle(skin).shade],startPoint:.topLeading,endPoint:.bottomTrailing).padding(-40))}.fixedSize().part("details")}
 if job.error,let again=job.again{
 Button(action:again){HStack(spacing:5){Image(systemName:"arrow.clockwise").font(.system(size:11,weight:.bold));Word("Retry")}}.buttonStyle(LowKey(side:9,height:min(25,height-10)))
 .fixedSize().help(job.whole ? "Download the missing ones again":"Try again").part("retry")
 }
 }
 if notice && job.ready{ // there is something to show
 Rectangle().fill(ivory.opacity(0.25)).frame(width:1,height:18).part("rule")
 Button(action:job.reveal){Image(systemName:"folder").frame(width:30,height:30).contentShape(Rectangle())}
 .accessibilityLabel("Show in Finder").help(job.whole ? "Show the downloads in Finder":"Show this song in Finder").part("open")
 }
 }.buttonStyle(.plain).foregroundStyle(ivory).font(.system(size:14+3*progress,weight:.medium)).padding(.leading,14+4*progress).padding(.trailing,notice && job.ready ? 9:14+4*progress).frame(height:height)
 .background{
 if notice{Button(action:dismiss){Color.clear.contentShape(Rectangle())}.buttonStyle(.plain).help(job.status+" · Click to enter another link").accessibilityLabel("Enter another link")}
 else if job.running{TapeProgress(status:job.status,caption:progressText,size:14+3*progress,lead:42+4*progress).clipShape(RoundedRectangle(cornerRadius:4)).part("status")}
 if done && !job.finishedLink.isEmpty && !reduceMotion{TapeProgress(status:"Downloading 100%",caption:job.status,size:14+3*progress,lead:42+4*progress).clipShape(RoundedRectangle(cornerRadius:4)).modifier(CompletionFade()).allowsHitTesting(false)}
 }.glassPanel()
 .overlay(RoundedRectangle(cornerRadius:4).strokeBorder(CaseStyle(skin).glow,lineWidth:2).opacity(fileTarget ? 1:0).allowsHitTesting(false))
 .onDrop(of:[UTType.fileURL],isTargeted:$fileTarget){items in receiveFile(items,nil)}
 .onPasteCommand(of:[UTType.fileURL]){items in _=receiveFile(items,nil)}
 }
 private var progressText:String{TapeProgress.percentage(job.status)==nil ? job.status:!job.step.isEmpty ? job.step:yt ? "Downloading media":"Downloading audio"}
 /// How far the download is, in the place of the link.
 private var running:some View{
 HStack(spacing:10){
 if job.status.hasPrefix("WAIT "),let end=Double(job.status.dropFirst(5)){
 TimelineView(.periodic(from:.now,by:1)){ctx in
 let left=max(0,Int(ceil(end-ctx.date.timeIntervalSince1970)))
 Text(left>0 ? "Waiting for the source · about \(left) s" : "Receiving audio…").monospacedDigit()
 }
 }else{Text(progressText).lineLimit(1).truncationMode(.tail).help(progressText)}
 Spacer(minLength:0)
 if let pct=TapeProgress.percentage(job.status){Text(String(format:"%.0f%%",pct.rounded(.down))).monospacedDigit().fixedSize()}
 }.shadow(color:.black,radius:1)
 }
 func receiveFile(_ providers:[NSItemProvider],_ point:CGPoint?)->Bool{
 guard let first=providers.first else{return false}
 let request=UUID();dropID=request;pending=nil;landing=nil
 first.loadDataRepresentation(forTypeIdentifier:UTType.fileURL.identifier){data,_ in
 guard let data,let url=URL(dataRepresentation:data,relativeTo:nil) else{return}
 DispatchQueue.main.async{
 guard request==dropID,Player.accepts(url) else{return}
 linking=false
 job.playLocal(url)
 guard let point else{return}
 release=point
 pending=job.player.ticket
 if job.player.artworkTicket==pending{land(job.player.ticket)}
 }
 }
 return true
 }
 func top(width:CGFloat,progress:CGFloat,height:CGFloat)->some View {
 let face=width-24
 let inputHeight=44+10*progress
 let controls=118+10*progress
 let compression=min(1,max(0,(controls-height)/(controls-91)))
 let gap=10-5*compression
 let space=max(0,height-controls)
 let visible=max(0,space-gap)
 let banner=max(60,visible)
 return VStack(alignment:.leading,spacing:gap) {
 Screen(player:job.player,banner:HStack(spacing:10){
 Cover(green:green).part("logo").frame(width:252,alignment:.leading)
 if progress>0.5{
 Button{gallery=true}label:{Color.clear.contentShape(Rectangle()).frame(maxWidth:.infinity).frame(height:banner)}.buttonStyle(.plain).help("Change the banner").accessibilityLabel("Change the banner")
 }else{Spacer(minLength:0)}
 }.padding(.horizontal,14).frame(width:face,height:banner).background{Cinema(selection:validFilm(film),automatic:cycling,excluded:excluded,cue:filmCue,changed:{playingFilm=$0}).frame(width:face,height:banner).allowsHitTesting(false)},logo:{Cover(green:green,words:$0)}).frame(width:face,height:banner).clipShape(RoundedRectangle(cornerRadius:4)).glassPanel()
 .overlay(alignment:banner<156 ? .trailing:.bottomLeading){
 ZStack{
 if normal(job.link) != nil {
 // A shallow banner keeps the preview beside the logo.
 let compact=face<600 || banner<200
 let limit=min(compact ? 248.0:322.0,banner<156 ? face-268:face*0.56)
 Preview(compact:compact,limit:limit,link:job.link).part("preview").padding(compact ? 5:8)
 .id(normal(job.link)).transition(reduceMotion ? .identity:.offset(y:9).combined(with:.opacity))
 }
 }.animation(reduceMotion ? nil:.easeOut(duration:0.30),value:normal(job.link))
 }.popover(isPresented:$gallery,arrowEdge:.leading){Gallery(playing:$playingFilm)}
 .frame(height:visible).clipped().opacity(min(1,visible/60)).part("banner")
 .padding(.bottom,min(0,space-gap))
 sourceField(progress,inputHeight-(inputHeight-32)*compression).part("link")
 HStack(spacing:12){
 if yt{
 SlotSwitch(name:"Download type",choices:[("video","Video"),("audio","Audio Only")],value:$mode,width:160).disabled(job.running).part("type")
 if mode=="audio"{
 DropKey(name:"Format",text:Sound.name(sound),choices:Sound.all.map{f in (Sound.name(f),sound==f,{sound=f})},width:92)
 .help(Sound.help).disabled(job.running).part("format")
 }
 }else{
 HStack(spacing:12){
 Text("Format").font(.system(size:12,weight:.semibold)).engraved().opacity(job.canFormat || job.local != nil ? 1:0.62).padding(.leading,6)
 if let file=job.local{
 Text(file.pathExtension.uppercased()).tracking(1).foregroundStyle(ivory).frame(width:100,height:36).glassPanel()
 }else{
 DropKey(name:"Format",text:format.uppercased(),choices:Sound.formats.map{f in (f.uppercased(),format==f,{format=f})}).disabled(job.running)
 }
 }.disabled(!job.canFormat).part("format")
 }
 if job.local != nil{
 Button{job.addToLibrary(library)}label:{
 HStack{Image(systemName:job.added != nil ? "checkmark":"plus");Word(job.added != nil ? "In Library":job.adding ? "Adding…":"Add to the Library").lineLimit(1).minimumScaleFactor(0.75)}
 }.buttonStyle(MainKey(hovered:false,ready:job.added==nil && !job.adding,running:false)).disabled(job.added != nil || job.adding).part("download")
 }else{
 Button{if job.running{job.stop()}else{download()}} label:{
 HStack{Image(systemName:job.running ? "stop.fill":done ? "checkmark":"arrow.down.to.line");Word(job.running ? "Cancel":done ? "Done":many.map{$0.spotify ? "Choose Songs":"Choose Videos"} ?? "Download").lineLimit(1).minimumScaleFactor(0.75)}
 }.buttonStyle(MainKey(hovered:downloadHovered,ready:(normal(job.link) != nil || many != nil) && !done && !job.error && !job.cancelling,running:job.running && !job.cancelling))
 .onHover{downloadHovered=$0}
 .disabled(job.cancelling || done || (normal(job.link)==nil && many==nil)).part("download")
 }
 }
 }.padding(.horizontal,12).padding(.vertical,12-5*compression).frame(width:width)
 }
 @StateObject var library=Library()
 @State var full=false
 @State private var oldSize:CGSize?
 @State private var exiting=false
 @State private var entering=false
 @Environment(\.accessibilityReduceMotion) private var reduceMotion
 func shelf(_ wide:Bool)->some View{
 Shelf(library:library,imported:job.added,player:job.player,wide:wide,pick:{entry in
 NSApp.keyWindow?.makeFirstResponder(nil)
 job.play(entry,from:Playlists.shared.current)
 },edit:{entry in
 NSApp.keyWindow?.makeFirstResponder(nil)
 if !job.running{job.local=nil;job.added=nil;job.link="";job.videoURL=nil;job.ready=false;job.status=""}
 job.player.startEdit(entry.src,recent:entry.name)
 },takeOut:{try job.takeOut($0,of:library)},delete:{try job.delete($0,of:library)})
 }
 var body:some View{
 GeometryReader{geo in
 let wide=entering ? geo.size != oldSize:(full && !(exiting && geo.size != oldSize))
 ConsoleLayout(expanded:wide,size:geo.size,source:{top(width:$0,progress:$1,height:$2)},library:shelf(wide),player:job.player)
 .onChange(of:wide){job.player.mode(wide)} // with the new arrangement, not after the movement
 .onReceive(NotificationCenter.default.publisher(for:.willWiden).merge(with:NotificationCenter.default.publisher(for:NSWindow.willEnterFullScreenNotification))){note in
 guard (note.object as? NSWindow)?.title=="Turnaround",!entering else{return} // the first of the two counts
 oldSize=geo.size;entering=true;exiting=false
 }
 .onReceive(NotificationCenter.default.publisher(for:.staysSmall)){_ in entering=false;oldSize=nil}
 .onReceive(NotificationCenter.default.publisher(for:NSWindow.willExitFullScreenNotification)){note in
 guard (note.object as? NSWindow)?.title=="Turnaround" else{return}
 Desk.shared.leave();gallery=false;oldSize=geo.size;entering=false;exiting=true
 }
 }.environment(\.caseID,CaseStyle(skin).id).onChange(of:skin){NotificationCenter.default.post(name:.newSurfaces,object:nil)}.background(Color(hex:0x191715))
 .overlayPreferenceValue(PartKey.self){parts in DeskView(player:job.player,parts:parts,wide:full).environment(\.caseID,CaseStyle(skin).id)}
 .collectParts()
 .overlayPreferenceValue(DiscAnchor.self){disc in
 GeometryReader{geo in
 if let disc{
 let box=geo[disc]
 let panel=box.insetBy(dx:-10,dy:-4)
 RoundedRectangle(cornerRadius:6).stroke(CaseStyle(skin).glow,lineWidth:2)
 .frame(width:geo.size.width-(full ? 52:40),height:panel.height)
 .position(x:geo.size.width/2,y:panel.midY)
 .shadow(color:CaseStyle(skin).glow,radius:6).opacity(targeted ? 1:0)
 .animation(reduceMotion ? nil:.easeOut(duration:0.16),value:targeted)
 if let landing{
 CoverLanding(origin:landing,target:box,artwork:job.player.image).id(dropID)
 }
 }
 }
 .allowsHitTesting(false).accessibilityHidden(true)
 }
 .onReceive(NotificationCenter.default.publisher(for:.styleFilmChosen)){note in
 guard let scene=note.object as? Int,playlist.contains(scene) else{return}
 film=scene;filmCue &+= 1
 }
 .onReceive(job.player.artworkReady){land($0)}
 .onReceive(job.player.trackChanged){_ in pending=nil;landing=nil}
 .onReceive(job.player.$file){song=$0}
 .onDrop(of:[UTType.fileURL],isTargeted:$targeted){providers,point in
 receiveFile(providers,point)
 }
 .modifier(PowerLights(player:job.player,busy:job.running))
 .environment(\.colorScheme,.dark)
 .onAppear{prepareStudioSurfaces();library.refresh();job.player.finished={[weak job,weak library] in if let job,let library{job.goOn(library)}}}
 .onChange(of:job.running){if !job.running{library.refresh()}}
 .onChange(of:job.arrived){library.refresh()}
 .onReceive(NotificationCenter.default.publisher(for:.newFolder)){_ in library.refresh()}
 .sheet(item:$choosing){from in Chooser(from:from,wide:full,job:job){choosing=nil}.environment(\.caseID,CaseStyle(skin).id)}
 .onReceive(NotificationCenter.default.publisher(for:NSWindow.didEnterFullScreenNotification)){note in
 guard (note.object as? NSWindow)?.title=="Turnaround" else{return}
 entering=false;exiting=false;job.player.mode(true);full=true
 }
 .onReceive(NotificationCenter.default.publisher(for:NSWindow.didExitFullScreenNotification)){note in
 guard (note.object as? NSWindow)?.title=="Turnaround" else{return}
 Desk.shared.leave();gallery=false;entering=false;exiting=false;full=false;oldSize=nil;job.player.mode(false)
 }
 .onChange(of:mode){job.videoURL=nil;job.ready=false;job.status="";job.detail="";job.error=false}
 .onChange(of:sound){job.videoURL=nil;job.ready=false;job.status="";job.detail="";job.error=false}
 .onChange(of:format){job.videoURL=nil;job.ready=false;job.status="";job.detail="";job.error=false}
 .onChange(of:job.link){old,new in
 if new.count>old.count+1,!job.running,let many{linking=false;choosing=many} // put in at once, not typed
 if !job.running && job.openPath(job.link){linking=false;return};guard !(job.link.isEmpty && done) else{return};job.finishedLink="";job.videoURL=nil;job.ready=false;job.status="";job.detail="";job.error=false}
 }
}
// The controls share a 44 pt strip with the window drag region. Keep the
// SwiftUI panel below it so timeline and drop coordinates stay panel-local.
final class ChassisKey:NSButton {
 enum Role:Int {case close,mini,expand}
 let role:Role
 var expanded=false {didSet{needsDisplay=true}}
 private var hovered=false {didSet{needsDisplay=true}}
 private var area:NSTrackingArea?
 init(_ role:Role){
 self.role=role
 super.init(frame:NSRect(x:8+role.rawValue*34,y:5,width:34,height:34))
 NotificationCenter.default.addObserver(self,selector:#selector(dress),name:.newSurfaces,object:nil)
 title="";isBordered=false;focusRingType = .exterior
 setButtonType(.momentaryChange)
 describe(["Close","Minimize","Enter Full Screen"][role.rawValue])
 }
 required init?(coder:NSCoder){fatalError()}
 @objc private func dress(){needsDisplay=true}
 func describe(_ label:String){toolTip=label;setAccessibilityLabel(label)}
 override var mouseDownCanMoveWindow:Bool{false}
 override func acceptsFirstMouse(for event:NSEvent?)->Bool{true}
 override func updateTrackingAreas(){
 super.updateTrackingAreas()
 if let area{removeTrackingArea(area)}
 let item=NSTrackingArea(rect:.zero,options:[.mouseEnteredAndExited,.activeAlways,.inVisibleRect],owner:self)
 addTrackingArea(item);area=item
 }
 override func mouseEntered(with event:NSEvent){hovered=true}
 override func mouseExited(with event:NSEvent){hovered=false}
 override func draw(_ dirtyRect:NSRect){
 NSGraphicsContext.saveGraphicsState()
 defer{NSGraphicsContext.restoreGraphicsState()}
 let x=bounds.midX,y=bounds.midY+(isHighlighted ? 1:0)
 let r:CGFloat=isHighlighted ? 12:13
 let circle=NSBezierPath(ovalIn:NSRect(x:x-r+0.5,y:y-r+0.5,width:2*r-1,height:2*r-1))
 NSColor(srgbRed:hovered ? 0.25:0.165,green:hovered ? 0.22:0.149,blue:hovered ? 0.19:0.133,alpha:1).setFill()
 circle.fill()
 let style=CaseStyle(UserDefaults.standard.object(forKey:"caseHardware") as? Int ?? 3)
 NSColor(style.sheen).withAlphaComponent(hovered ? 0.72:0.42).setStroke()
 circle.lineWidth=1;circle.stroke()
 let path=NSBezierPath()
 path.lineWidth=1.55;path.lineCapStyle = .round;path.lineJoinStyle = .round
 func line(_ a:CGFloat,_ b:CGFloat,_ d:CGFloat,_ e:CGFloat){
 path.move(to:CGPoint(x:x+a,y:y+b));path.line(to:CGPoint(x:x+d,y:y+e))
 }
 switch role{
 case .close:line(-4,-4,4,4);line(-4,4,4,-4)
 case .mini:line(-4.8,0,4.8,0)
 case .expand:
 for sign:CGFloat in [-1,1]{
 let a=sign*4.8,b=sign*1.3,t=expanded ? b:a
 line(a,a,b,b);line(t,a,t,b);line(a,t,b,t)
 }
 }
 NSColor(style.text).setStroke();path.stroke()
 }
}
final class ChassisBar:NSView{
 let keys=[ChassisKey(.close),ChassisKey(.mini),ChassisKey(.expand)]
 let wave=WaveKey()
 var minimizeOnExit=false
 override init(frame:NSRect){
 super.init(frame:frame)
 let styles=NSHostingView(rootView:StyleKnob())
 styles.safeAreaRegions=[]
 styles.translatesAutoresizingMaskIntoConstraints=false
 addSubview(styles)
 NSLayoutConstraint.activate([styles.trailingAnchor.constraint(equalTo:trailingAnchor,constant:-7),styles.centerYAnchor.constraint(equalTo:centerYAnchor),styles.widthAnchor.constraint(equalToConstant:38),styles.heightAnchor.constraint(equalToConstant:38)])
 for key in keys{key.target=self;key.action=#selector(press(_:));addSubview(key)}
 addSubview(wave)
 }
 override func layout(){super.layout();wave.frame=NSRect(x:bounds.midX-28,y:5,width:56,height:34)}
 required init?(coder:NSCoder){fatalError()}
 override var isFlipped:Bool{true}
 override var mouseDownCanMoveWindow:Bool{true}
 override func mouseDown(with event:NSEvent){window?.performDrag(with:event)}
 @objc func press(_ sender:ChassisKey){
 guard let window else{return}
 switch sender.role{
 case .close:window.performClose(sender)
 case .mini:
 if window.styleMask.contains(.fullScreen){minimizeOnExit=true;window.toggleFullScreen(sender)}
 else{window.performMiniaturize(sender)}
 case .expand:window.toggleFullScreen(sender)
 }
 }
 override func draw(_ dirtyRect:NSRect){
 NSColor(srgbRed:25/255,green:23/255,blue:21/255,alpha:1).setFill();bounds.fill()
 }
}
final class ChassisWindow:NSWindow{
 var flight:Flight?
 /// While it is arranged out of sight the window may be as large as it likes.
 var free=false
 override func constrainFrameRect(_ frame:NSRect,to screen:NSScreen?)->NSRect{free ? frame:super.constrainFrameRect(frame,to:screen)}
 private func change(_ sender:Any?){super.toggleFullScreen(sender)}
 override func toggleFullScreen(_ sender:Any?){if attachedSheet != nil{NSSound.beep();return};(contentViewController as? ChassisController)?.bar.wave.dismiss();if let flight{flight.prepare{self.change(sender)}}else{change(sender)}}
}
final class ChassisController:NSViewController,NSWindowDelegate{
 let bar=ChassisBar(frame:.zero)
 let panel:NSHostingController<Panel>
 private weak var player:Player?
 init(job:Job){
 player=job.player;panel=NSHostingController(rootView:Panel(job:job));panel.sizingOptions=[]
 super.init(nibName:nil,bundle:nil)
 }
 required init?(coder:NSCoder){fatalError()}
 override func loadView(){
 let root=NSView(frame:NSRect(x:0,y:0,width:516,height:777))
 view=root;addChild(panel)
 for child in [bar,panel.view]{
 child.translatesAutoresizingMaskIntoConstraints=false;root.addSubview(child)
 NSLayoutConstraint.activate([child.leadingAnchor.constraint(equalTo:root.leadingAnchor),child.trailingAnchor.constraint(equalTo:root.trailingAnchor)])
 }
 NSLayoutConstraint.activate([bar.topAnchor.constraint(equalTo:root.topAnchor),bar.heightAnchor.constraint(equalToConstant:44),panel.view.topAnchor.constraint(equalTo:bar.bottomAnchor),panel.view.bottomAnchor.constraint(equalTo:root.bottomAnchor)])
 }
 func makeWindow()->NSWindow{
 let win=ChassisWindow(contentViewController:self);win.flight=Flight(win)
 win.flight?.unseen={[weak player] in player?.unseen=$0;Showcase.shown?.hold($0)}
 win.flight?.outside={[weak player] in
 var e=Extras()
 if let p=player{if p.duration>0{e.pin=(p.pin-p.offset)*p.zoom};if !p.hasFilm{e.film=Showcase.shown?.still();e.logo=MainActor.assumeIsolated{Cover.picture()}}}
 return e
 }
 win.styleMask=[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView]
 win.title="Turnaround";win.titleVisibility = .hidden;win.titlebarAppearsTransparent=true
 win.titlebarSeparatorStyle = .none
 win.appearance=NSAppearance(named:.darkAqua);win.isReleasedWhenClosed=false
 win.collectionBehavior=[.fullScreenPrimary];win.delegate=self
 win.contentMinSize=NSSize(width:500,height:504)
 win.setContentSize(NSSize(width:516,height:min(777,(NSScreen.main?.visibleFrame.height ?? 900)-24)))
 updateBar(win)
 return win
 }
 func customWindowsToEnterFullScreen(for window:NSWindow)->[NSWindow]?{flight(window)?.cast(entering:true)}
 func window(_ window:NSWindow,startCustomAnimationToEnterFullScreenWithDuration duration:TimeInterval){flight(window)?.enter();updateBar(window)}
 func windowDidFailToEnterFullScreen(_ window:NSWindow){flight(window)?.fail();updateBar(window)}
 func customWindowsToExitFullScreen(for window:NSWindow)->[NSWindow]?{flight(window)?.cast(entering:false)}
 func window(_ window:NSWindow,startCustomAnimationToExitFullScreenWithDuration duration:TimeInterval){flight(window)?.exit();updateBar(window)}
 private func flight(_ window:NSWindow)->Flight?{(window as? ChassisWindow)?.flight}
 // In native fullscreen AppKit reparents the standard controls into
 // a separate sliding title bar. Hide only that host, never the app window.
 private weak var floatingBar:NSWindow?
 private var floatingAlpha:NSKeyValueObservation?
 private var oldIgnoresMouse=false
 private func releaseFloatingBar(){
 floatingAlpha=nil
 floatingBar?.ignoresMouseEvents=oldIgnoresMouse
 floatingBar=nil
 }
 func updateBar(_ win:NSWindow){
 for kind:NSWindow.ButtonType in [.closeButton,.miniaturizeButton,.zoomButton]{win.standardWindowButton(kind)?.isHidden=true}
 let expanded=win.styleMask.contains(.fullScreen)
 if expanded,let host=win.standardWindowButton(.closeButton)?.window,host !== win,host.contentViewController !== self{
 if floatingBar !== host{
 releaseFloatingBar()
 floatingBar=host
 // AppKit resets alpha on each menu-bar reveal, even with no toolbar.
 floatingAlpha=host.observe(\.alphaValue,options:[.new]){[weak win] panel,_ in
 guard let win,panel !== win,panel.alphaValue>0 else{return}
 panel.alphaValue=0
 }
 oldIgnoresMouse=host.ignoresMouseEvents
 }
 host.ignoresMouseEvents=true
 host.alphaValue=0
 }else if !expanded{releaseFloatingBar()}
 bar.keys[2].expanded=expanded;bar.keys[2].describe(expanded ? "Exit Full Screen":"Enter Full Screen")
 }
 /// Minimized, or wholly behind other windows: the song plays on, but nothing is drawn. Not at once, for the window may only be on its way.
 func windowDidChangeOcclusionState(_ notification:Notification){
 guard let win=notification.object as? NSWindow,let head=player?.head else{return}
 if win.occlusionState.contains(.visible){head.seen=true;return}
 DispatchQueue.main.asyncAfter(deadline:.now()+1){[weak win] in if win?.occlusionState.contains(.visible)==false{head.seen=false}}
 }
 func windowDidEnterFullScreen(_ notification:Notification){if let win=notification.object as? NSWindow{updateBar(win);flight(win)?.arrive()}}
 func windowDidExitFullScreen(_ notification:Notification){
 guard let win=notification.object as? NSWindow else{return}
 updateBar(win);flight(win)?.arrive()
 if bar.minimizeOnExit{bar.minimizeOnExit=false;let go={DispatchQueue.main.async{win.performMiniaturize(nil)}};if let f=flight(win){f.whenLanded(go)}else{go()}}
 }
 func windowDidFailToExitFullScreen(_ window:NSWindow){bar.minimizeOnExit=false;flight(window)?.fail();updateBar(window)}
}

class Delegate:NSObject,NSApplicationDelegate {
 var window:NSWindow!
 let job=Job()
 func applicationDidFinishLaunching(_ notification:Notification){
 // copies made for playing, left behind if the app could not close properly last time
 for file in (try? fm.contentsOfDirectory(at:fm.temporaryDirectory,includingPropertiesForKeys:[.contentModificationDateKey])) ?? [] where ((try? file.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate) ?? .now)<Date.now-86400 && file.lastPathComponent.range(of:"^(Turnaround|Spotider)-[0-9A-F-]{36}\\.(caf|mp4|spotdl|dmg)$",options:.regularExpression) != nil{try? fm.removeItem(at:file)}
 let menu=NSMenu(), root=menu.addItem(withTitle:"Turnaround",action:nil,keyEquivalent:""), sub=NSMenu()
 root.submenu=sub
 sub.addItem(withTitle:"About Turnaround",action:#selector(about),keyEquivalent:"").target=self
 sub.addItem(withTitle:"Settings…",action:#selector(settings),keyEquivalent:",").target=self
 sub.addItem(withTitle:"Check for Updates…",action:#selector(update),keyEquivalent:"").target=self;sub.addItem(.separator())
 sub.addItem(withTitle:"Hide Turnaround",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
 sub.addItem(withTitle:"Hide Others",action:#selector(NSApplication.hideOtherApplications(_:)),keyEquivalent:"h").keyEquivalentModifierMask=[.command,.option]
 sub.addItem(withTitle:"Show All",action:#selector(NSApplication.unhideAllApplications(_:)),keyEquivalent:"")
 sub.addItem(.separator());sub.addItem(withTitle:"Quit Turnaround",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
 let file=menu.addItem(withTitle:"File",action:nil,keyEquivalent:""), files=NSMenu(title:"File")
 file.submenu=files
 files.addItem(withTitle:"Open…",action:#selector(openFile),keyEquivalent:"o").target=self
 files.addItem(withTitle:"Show Download Folder",action:#selector(showFolder),keyEquivalent:"").target=self
 let edit=menu.addItem(withTitle:"Edit",action:nil,keyEquivalent:""), edits=NSMenu(title:"Edit")
 edit.submenu=edits
 edits.addItem(withTitle:"Undo",action:#selector(undoStep),keyEquivalent:"z").target=self;edits.addItem(.separator())
 for (name,key,sel) in [("Select All","a","selectAll:"),("Copy","c","copy:"),("Paste","v","paste:"),("Cut","x","cut:")]{edits.addItem(withTitle:name,action:NSSelectorFromString(sel),keyEquivalent:key)}
 edits.addItem(.separator());edits.addItem(withTitle:"Search Library",action:#selector(find),keyEquivalent:"f").target=self
 let frame=menu.addItem(withTitle:"Window",action:nil,keyEquivalent:""), frames=NSMenu(title:"Window")
 frame.submenu=frames
 frames.addItem(withTitle:"Minimize",action:#selector(minimize),keyEquivalent:"m").target=self
 frames.addItem(withTitle:"Enter Full Screen",action:#selector(NSWindow.toggleFullScreen(_:)),keyEquivalent:"f").keyEquivalentModifierMask=[.command,.control]
 frames.addItem(withTitle:"Close Window",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
 NSApp.mainMenu=menu
 NSEvent.addLocalMonitorForEvents(matching:.keyDown){[weak self] event in
 guard let self=self,event.window==self.window,
 event.modifierFlags.intersection([.command,.option,.control]).isEmpty else{return event}
 let p=self.job.player
 let writing=self.window.firstResponder is NSTextView
 if event.keyCode==49,!(writing && p.typing){
 if !event.isARepeat{
 p.spaceDown=true;p.toggle()
 DispatchQueue.main.asyncAfter(deadline:.now()+0.09){p.spaceDown=false}
 }
 return nil
 }
 if writing{return event}
 if Desk.shared.open,[36,53,76,123,124,125,126].contains(event.keyCode){return event} // they belong to the choice
 let step=event.modifierFlags.contains(.shift) ? 0.1:1.0
 switch event.keyCode{
 case 123:p.seek(p.at-step)
 case 124:p.seek(p.at+step)
 case 53 where p.fullEdit && p.blading:p.blading=false
 case 53 where p.edit != nil:p.cancelEdit()
 case 51 where p.fullEdit,117 where p.fullEdit:p.deletePiece()
 default:
 switch event.charactersIgnoringModifiers?.lowercased(){
 case "+","=":p.zoomAtPin(2)
 case "-","_":p.zoomAtPin(0.5)
 case ",","<","，","《":if p.studio{p.nudge(false,fine:event.modifierFlags.contains(.shift))}
 case ".",">","。","》":if p.studio{p.nudge(true,fine:event.modifierFlags.contains(.shift))}
 case "s" where p.fullEdit:if !event.isARepeat{p.splitEdit()}
 case "t" where p.fullEdit:if !event.isARepeat{self.slipDown=ProcessInfo.processInfo.systemUptime;self.slipWas=p.slipping;p.slipping=true}
 case "b" where p.fullEdit:if !event.isARepeat{p.blading.toggle()}
 case "b","m":if !event.isARepeat{p.addMark()}
 case "r":if !event.isARepeat{p.replay()}
 case "l":if !event.isARepeat{p.toggleLoop()}
 default:return event
 }
 }
 return nil
 }
 // T: held, it lets the inside of a piece move; pressed once, it stays that way until it is pressed again
 NSEvent.addLocalMonitorForEvents(matching:.keyUp){[weak self] event in
 if let self,let down=self.slipDown,event.keyCode==17 || event.charactersIgnoringModifiers?.lowercased()=="t"{
 self.slipDown=nil
 if self.slipWas || ProcessInfo.processInfo.systemUptime-down>0.3{self.job.player.slipping=false}
 }
 return event
 }
 NotificationCenter.default.addObserver(forName:NSApplication.didResignActiveNotification,object:nil,queue:.main){[weak self] _ in self?.slipDown=nil;if self?.job.player.slipping==true{self?.job.player.slipping=false}}
 window=ChassisController(job:job).makeWindow()
 window.center();window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
 DispatchQueue.main.async{self.window.makeFirstResponder(nil)} // the keys are for practising, not for the link field
 remote=Remote(job.player)
 Update.shared.hold={[weak job] in job?.running==true ? "A song is still downloading. Update when it is done.":job?.player.editSaving==true ? "A song is still being written. Update when it is done.":nil}
 DispatchQueue.main.asyncAfter(deadline:.now()+1){(self.window as? ChassisWindow)?.flight?.warm()}
 DispatchQueue.main.asyncAfter(deadline:.now()+3){[weak self] in
 Update.shared.look{ // shown once for each version, and not while someone plays; the lamp at the wave stays
 guard let self,!self.job.player.isPlaying,let wave=(self.window.contentViewController as? ChassisController)?.bar.wave else{return}
 wave.present(.front)
 }
 }
 // asked to quit from outside: do it properly, so that nothing is lost
 signal(SIGTERM){_ in}
 let s=DispatchSource.makeSignalSource(signal:SIGTERM,queue:.main);s.setEventHandler{NSApp.terminate(nil)};s.resume();termination=s
 }
 private var slipDown:Double?,slipWas=false
 private var remote:Remote?,termination:DispatchSourceSignal?
 @objc func undoStep(){
 if let text=window.firstResponder as? NSTextView{text.undoManager?.undo()}else{job.player.undoEdit()}
 }
 @objc func openFile(){window.makeKeyAndOrderFront(nil);if window.attachedSheet==nil{window.makeFirstResponder(nil);job.chooseFile()}}
 @objc func showFolder(){Places.show()}
 @objc func find(){NotificationCenter.default.post(name:.findSong,object:nil)}
 @objc func about(){window.makeKeyAndOrderFront(nil);(window.contentViewController as? ChassisController)?.bar.wave.show()}
 @objc func settings(){window.makeKeyAndOrderFront(nil);if let wave=(window.contentViewController as? ChassisController)?.bar.wave{wave.dismiss();wave.present(.setup)}}
 @MainActor @objc func update(){
 window.makeKeyAndOrderFront(nil)
 if let wave=(window.contentViewController as? ChassisController)?.bar.wave,!wave.open{wave.show()}
 if case .found=Update.shared.state{}else{Update.shared.check()}
 }
 @objc func minimize(){if let bar=(window.contentViewController as? ChassisController)?.bar{bar.press(bar.keys[1])}}
 /// ⌘V while no text field has the keyboard.
 @objc func paste(_ sender:Any?){
 if job.pasteFile(){return}
 let text=pasted();guard !job.running,normal(text) != nil || collection(text) != nil else{return}
 job.link=text;job.typeLink+=1
 }
 func application(_ application:NSApplication,open urls:[URL]){
 if let url=urls.first(where:Player.accepts){job.playLocal(url);window?.makeKeyAndOrderFront(nil)}
 }
 func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{true}
 func applicationWillTerminate(_ notification:Notification){if job.running{job.stop()};job.player.remember();job.player.leaveEdit();Edit.stop();job.player.dispose()}
}
Slot.moveIn()
let app=NSApplication.shared, delegate=Delegate()
app.delegate=delegate;app.setActivationPolicy(.regular);app.run()
