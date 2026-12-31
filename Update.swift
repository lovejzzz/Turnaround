import AppKit
import CryptoKit
import SwiftUI

/// Looks on GitHub for a newer Turnaround and puts it in place of this one. Only a copy signed by the same developer is accepted.
@MainActor final class Update:ObservableObject{
 static let shared=Update()
 enum State:Equatable{case idle,checking,current(String),found(String),loading(String,Int),installing,failed(String)}
 @Published private(set) var state=State.idle
 @Published private(set) var notes=[String]()
 /// Downloads and unfinished work first.
 var hold:()->String?={nil}
 static let page=URL(string:"https://github.com/lovejzzz/Turnaround/releases/latest")!
 private nonisolated static let feed=ProcessInfo.processInfo.environment["TURNAROUND_FEED"].flatMap(URL.init(string:)) ?? URL(string:"https://api.github.com/repos/lovejzzz/Turnaround/releases/latest")! // the variable is for tests; what it leads to must be signed all the same
 private nonisolated static let signer="anchor apple generic and identifier \"local.tianxing.spotdlmac\" and certificate leaf[subject.OU] = \"8256HF43H5\""
 private struct Release:Decodable{
  struct Asset:Decodable{let name:String,size:Int,digest:String?,browser_download_url:URL}
  let tag_name:String,body:String?,assets:[Asset]
 }
 private struct Trouble:Error{let text:String;init(_ t:String){text=t}}
 private var asset:Release.Asset?
 private var version=""
 private var watch:NSKeyValueObservation?
 static var mine:String{Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"}
 nonisolated static func newer(_ a:String,than b:String)->Bool{
  func n(_ s:String)->[Int]{s.split{!$0.isNumber}.map{Int($0) ?? 0}}
  let x=n(a),y=n(b)
  for i in 0..<max(x.count,y.count){let p=i<x.count ? x[i]:0,q=i<y.count ? y[i]:0;if p != q{return p>q}}
  return false
 }
 var busy:Bool{switch state{case .checking,.loading,.installing:return true;default:return false}}

 func check(){
  guard !busy else{return}
  state = .checking;asset=nil;notes=[]
  Task{
   async let tools=Self.refreshTools()
   do{
    let found=try await Self.latest(),fresh=await tools
    if let found,take(found){return}
    state = .current(fresh ? "Up to date. The download tools were renewed.":"Turnaround is up to date")
   }catch{_=await tools;state = .failed("Couldn’t reach GitHub. Check your connection.")}
  }
 }
 // MARK: when the app opens
 nonisolated static let quietly="checkWhenOpening",told="updateTold"
 /// Asks once, without a word when there is nothing new or no connection. `tell` is called the first time a version is seen.
 func look(_ tell:@escaping()->Void){
  guard UserDefaults.standard.object(forKey:Self.quietly) as? Bool ?? true,state == .idle else{return}
  Task{
   guard let found=try? await Self.latest(),state == .idle,take(found),case .found(let v)=state else{return} // meanwhile it may have been asked by hand
   if UserDefaults.standard.string(forKey:Self.told) != v{UserDefaults.standard.set(v,forKey:Self.told);tell()}
  }
 }
 /// True when this is newer than the app.
 private func take(_ found:Release)->Bool{
  let v=String(found.tag_name.drop{!$0.isNumber})
  guard Self.newer(v,than:Self.mine),let file=found.assets.first(where:{$0.name.hasPrefix("Turnaround-") && $0.name.hasSuffix(".dmg")}) else{return false}
  version=v;asset=file
  notes=(found.body ?? "").split(separator:"\n").filter{$0.hasPrefix("- ") || $0.hasPrefix("* ")}.prefix(6).map{String($0.dropFirst(2))}
  state = .found(v);return true
 }
 private nonisolated static func latest() async throws->Release?{
  var ask=URLRequest(url:feed,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:20)
  ask.setValue("application/vnd.github+json",forHTTPHeaderField:"Accept");ask.setValue("Turnaround",forHTTPHeaderField:"User-Agent")
  let (data,answer)=try await URLSession.shared.data(for:ask)
  if let code=(answer as? HTTPURLResponse)?.statusCode{
   if code==404{return nil} // nothing published yet
   guard code==200 else{throw URLError(.badServerResponse)}
  }
  return try JSONDecoder().decode(Release.self,from:data)
 }

 // MARK: the download tools
 /// A newer yt-dlp, if there is one. True when something new came.
 @discardableResult nonisolated static func refreshTools() async->Bool{
  UserDefaults.standard.set(Date.now,forKey:"toolsChecked")
  guard let script=Bundle.main.path(forResource:"fresh",ofType:"py") else{return false}
  return await withCheckedContinuation{done in
   DispatchQueue.global(qos:.utility).async{
    let p=Process(),out=Pipe()
    p.executableURL=runtime;p.arguments=["-I",script];p.standardOutput=out;p.standardError=FileHandle.nullDevice;p.standardInput=FileHandle.nullDevice
    do{try p.run()}catch{done.resume(returning:false);return}
    let said=String(data:out.fileHandleForReading.readDataToEndOfFile(),encoding:.utf8) ?? "";p.waitUntilExit()
    done.resume(returning:said.hasPrefix("updated"))
   }
  }
 }
 /// Once a day at most, beside a download. The next download uses what came.
 nonisolated static func refreshNowAndThen(){
  if let last=UserDefaults.standard.object(forKey:"toolsChecked") as? Date,abs(last.timeIntervalSinceNow)<86400{return}
  Task.detached(priority:.utility){await refreshTools()}
 }

 // MARK: putting it in place
 func install(){
  guard case .found=state,let asset else{return}
  if let reason=hold(){state = .failed(reason);return}
  let app=Bundle.main.bundleURL.standardizedFileURL,v=version
  guard !app.path.contains("/AppTranslocation/"),!app.path.hasPrefix("/Volumes/"),app.pathExtension=="app" else{state = .failed("Move Turnaround to Applications first, then open it from there.");return}
  guard fm.isWritableFile(atPath:app.deletingLastPathComponent().path) else{state = .failed("Turnaround can’t write to its folder.");return}
  state = .loading(v,0)
  Task{
   do{
    let image=try await fetch(asset)
    defer{try? fm.removeItem(at:image)}
    if let reason=hold(){throw Trouble(reason)}
    state = .installing
    try await Task.detached(priority:.userInitiated){try Self.replace(app,from:image,version:v)}.value
    // open the new one as soon as this one is gone
    let p=Process();p.executableURL=URL(fileURLWithPath:"/bin/sh")
    p.arguments=["-c","while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; exec /usr/bin/open \"$2\"","sh",String(getpid()),app.path]
    try p.run()
    NSApp.terminate(nil)
   }catch let t as Trouble{state = .failed(t.text)}
   catch{state = .failed("The update didn’t work. Nothing was changed.")}
  }
 }
 private func fetch(_ asset:Release.Asset) async throws->URL{
  let to=fm.temporaryDirectory.appendingPathComponent("Turnaround-"+UUID().uuidString+".dmg"),v=version
  let file:URL=try await withCheckedThrowingContinuation{done in
   let task=URLSession.shared.downloadTask(with:asset.browser_download_url){url,answer,error in
    if let code=(answer as? HTTPURLResponse)?.statusCode,code != 200{done.resume(throwing:URLError(.badServerResponse));return}
    guard let url else{done.resume(throwing:error ?? URLError(.unknown));return}
    do{try FileManager.default.moveItem(at:url,to:to);done.resume(returning:to)}catch{done.resume(throwing:error)}
   }
   watch=task.progress.observe(\.fractionCompleted){p,_ in
    let n=Int(p.fractionCompleted*100)
    DispatchQueue.main.async{if case .loading(_,let old)=self.state,n>old{self.state = .loading(v,min(100,n))}}
   }
   task.resume()
  }
  watch=nil
  do{try await Task.detached{
   let handle=try FileHandle(forReadingFrom:file);defer{try? handle.close()}
   var sum=SHA256(),size=0
   while let part=try handle.read(upToCount:4<<20),!part.isEmpty{sum.update(data:part);size+=part.count}
   let hex=sum.finalize().map{String(format:"%02x",$0)}.joined()
   guard size==asset.size,asset.digest.map({$0=="sha256:"+hex}) ?? true else{throw Trouble("The download was damaged. Try again.")}
  }.value}catch{try? fm.removeItem(at:file);throw error}
  return file
 }
 private nonisolated static func run(_ tool:String,_ args:[String])->Bool{
  let p=Process();p.executableURL=URL(fileURLWithPath:tool);p.arguments=args
  p.standardOutput=FileHandle.nullDevice;p.standardError=FileHandle.nullDevice;p.standardInput=FileHandle.nullDevice
  do{try p.run()}catch{return false}
  p.waitUntilExit();return p.terminationStatus==0
 }
 private nonisolated static func genuine(_ app:URL)->Bool{run("/usr/bin/codesign",["--verify","--deep","--strict","-R="+signer,app.path])}
 private nonisolated static func replace(_ app:URL,from image:URL,version:String) throws{
  let fm=FileManager.default
  let mount=fm.temporaryDirectory.appendingPathComponent("Turnaround-"+UUID().uuidString)
  try fm.createDirectory(at:mount,withIntermediateDirectories:true)
  guard run("/usr/bin/hdiutil",["attach","-quiet","-nobrowse","-readonly","-noautoopen","-mountpoint",mount.path,image.path]) else{try? fm.removeItem(at:mount);throw Trouble("The disk image can’t be opened.")}
  defer{if !run("/usr/bin/hdiutil",["detach","-quiet",mount.path]){_=run("/usr/bin/hdiutil",["detach","-quiet","-force",mount.path])};rmdir(mount.path)}
  // beside the old one, on the same disk, so that they can change places in one step
  let room=try fm.url(for:.itemReplacementDirectory,in:.userDomainMask,appropriateFor:app,create:true)
  defer{try? fm.removeItem(at:room)}
  let new=room.appendingPathComponent("Turnaround.app")
  guard run("/usr/bin/ditto",[mount.appendingPathComponent("Turnaround.app").path,new.path]) else{throw Trouble("There is not enough space for the update.")}
  guard genuine(new) else{throw Trouble("The update isn’t signed by its maker. Nothing was changed.")}
  guard let info=NSDictionary(contentsOf:new.appendingPathComponent("Contents/Info.plist")),info["CFBundleShortVersionString"] as? String==version else{throw Trouble("The update isn’t the version it says. Nothing was changed.")}
  do{_=try fm.replaceItemAt(app,withItemAt:new)}catch{throw Trouble("macOS didn’t allow the change. Get the new version from GitHub.")}
 }
}
/// The line in About.
struct UpdateRow:View{
 @ObservedObject private var update=Update.shared
 let ivory:Color
 @AppStorage("caseHardware") private var skin=3
 private var current:Bool{if case .current=update.state{return true};return false}
 /// How far the download is; full while the new version is put in place.
 private var filled:Double?{
  switch update.state{case .loading(_,let n):return Double(n)/100;case .installing:return 1;default:return nil}
 }
 private var line:(String,String?){ // what it says, and the word to press
  switch update.state{
  case .idle:return ("Check for Updates",nil)
  case .checking:return ("Checking…",nil)
  case .current(let t):return (t,nil)
  case .found(let v):return ("Version "+v+" is here","Update")
  case .loading(let v,let n):return ("Downloading "+v+"… \(n)%",nil)
  case .installing:return ("Installing… Turnaround will reopen",nil)
  case .failed(let t):return (t,"Try Again")
  }
 }
 var body:some View{
  VStack(alignment:.leading,spacing:8){
   Button{if case .found=update.state{update.install()}else{update.check()}}label:{
    HStack(spacing:8){
     Group{if update.state == .idle{Word(line.0,cap:8.6)}else{Text(line.0).font(.system(size:13,weight:.semibold)).monospacedDigit()}}.lineLimit(4).multilineTextAlignment(.leading).fixedSize(horizontal:false,vertical:true)
     if current{Image(systemName:"checkmark.circle.fill").font(.system(size:15,weight:.bold)).symbolRenderingMode(.palette).foregroundStyle(.white,Color(hex:0x2fb457)).transition(.scale(scale:0.4).combined(with:.opacity)).accessibilityHidden(true)}
     Spacer(minLength:6)
     if filled != nil{EmptyView()}
     else if update.busy{ProgressView().controlSize(.small)}
     else if let word=line.1{Text(word).font(.system(size:12,weight:.bold)).foregroundStyle(CaseStyle(skin).glow).fixedSize()}
     else{Image(systemName:"arrow.triangle.2.circlepath").font(.system(size:11,weight:.bold)).foregroundStyle(ivory.opacity(0.62)).accessibilityHidden(true)}
    }.foregroundStyle(ivory).padding(.horizontal,13).padding(.vertical,8).frame(minHeight:38)
    .background{if let filled{
     TimelineView(.animation(minimumInterval:1.0/24,paused:filled<1)){time in
      TapeWave(fill:filled,scan:filled<1 ? nil:time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:2.6)/2.6,quiet:0,glow:CaseStyle(skin).glow).animation(.easeOut(duration:0.35),value:filled)
     }.clipShape(RoundedRectangle(cornerRadius:4))
    }}
    .background{LowFace().padding(2.5).opacity(update.busy ? 0:1)}
    .glassPanel().contentShape(Rectangle()).animation(.easeOut(duration:0.25),value:current)
   }.buttonStyle(.plain).allowsHitTesting(!update.busy)
   if case .found=update.state,!update.notes.isEmpty{
    VStack(alignment:.leading,spacing:4){ForEach(update.notes,id:\.self){Text("• "+$0).font(.system(size:12)).fixedSize(horizontal:false,vertical:true)}}.engraved().padding(.horizontal,5)
   }
   if case .failed=update.state{Button{NSWorkspace.shared.open(Update.page)}label:{Text("Open the download page").underline().font(.system(size:12,weight:.semibold)).engraved()}.buttonStyle(.plain).padding(.horizontal,5)}
  }
 }
}
