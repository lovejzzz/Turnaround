import SwiftUI
import AVFoundation

// Trimming a song: either only here, where the file stays whole and the player opens a part of it, or in the file itself.
enum Trim{
 private static func plain(_ url:URL)->URL{url.standardizedFileURL.resolvingSymlinksInPath()}
 private static func key(_ url:URL)->String{"trim."+plain(url).path}
 private static func size(_ url:URL)->Double{((try? fm.attributesOfItem(atPath:plain(url).path))?[.size] as? Double) ?? -1}
 /// The part of the file that counts as the song. A file of another size is another file.
 static func of(_ url:URL)->ClosedRange<Double>?{
  guard let s=UserDefaults.standard.array(forKey:key(url)) as? [Double],s.count==3,s[0]>=0,s[1]-s[0]>=0.1,s[2]==size(url) else{return nil}
  return s[0]...s[1]
 }
 static func set(_ url:URL,_ part:ClosedRange<Double>?){
  if let part{UserDefaults.standard.set([part.lowerBound,part.upperBound,size(url)],forKey:key(url))}
  else{UserDefaults.standard.removeObject(forKey:key(url))}
 }
 /// The file goes away, so what is known about it counts from its beginning again.
 static func forget(_ url:URL,_ part:ClosedRange<Double>?){
  if let part{Player.shift(plain(url),by:part.lowerBound,into:nil)}
  set(url,nil)
 }
 /// Copies a part of a song to a file of its own, to the sample.
 static func section(_ whole:AVAudioFile,_ part:ClosedRange<Double>)->URL?{
  let format=whole.processingFormat,hz=format.sampleRate
  let from=AVAudioFramePosition(part.lowerBound*hz),to=min(whole.length,AVAudioFramePosition((part.upperBound*hz).rounded()))
  let out=fm.temporaryDirectory.appendingPathComponent("Turnaround-"+UUID().uuidString+".caf")
  guard to-from>1,let buffer=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:65536) else{return nil}
  do{
   let file=try AVAudioFile(forWriting:out,settings:format.settings,commonFormat:format.commonFormat,interleaved:format.isInterleaved)
   whole.framePosition=from;var left=to-from
   while left>0{
    try whole.read(into:buffer,frameCount:AVAudioFrameCount(min(65536,left)))
    guard buffer.frameLength>0 else{break}
    try file.write(from:buffer);left-=AVAudioFramePosition(buffer.frameLength)
   }
   return out
  }catch{try? fm.removeItem(at:out);return nil}
 }
 private struct Cut:Decodable{let file:String,from:Double,length:Double}
 /// Writes the shorter file beside the old one, puts the old one in the Trash and the new one in its place.
 static func write(_ url:URL,_ part:ClosedRange<Double>) throws{
  struct Trouble:LocalizedError{let errorDescription:String?}
  let url=plain(url),p=Process(),out=Pipe()
  p.executableURL=runtime
  p.arguments=["-I",Bundle.main.path(forResource:"library",ofType:"py")!,"--trim",url.path,String(part.lowerBound),String(part.upperBound)]
  p.standardOutput=out;p.standardError=FileHandle.nullDevice;p.standardInput=FileHandle.nullDevice
  try p.run()
  let data=out.fileHandleForReading.readDataToEndOfFile();p.waitUntilExit()
  guard p.terminationStatus==0,let cut=try? JSONDecoder().decode(Cut.self,from:data) else{throw Trouble(errorDescription:"The file could not be trimmed. Nothing was changed.")}
  let new=URL(fileURLWithPath:cut.file)
  do{
   if let born=(try? fm.attributesOfItem(atPath:url.path))?[.creationDate]{try? fm.setAttributes([.creationDate:born],ofItemAtPath:new.path)} // keeps its place in the library
   var old:NSURL?
   try fm.trashItem(at:url,resultingItemURL:&old)
   do{try fm.moveItem(at:new,to:url)}catch{if let old{try? fm.moveItem(at:old as URL,to:url)};throw error}
  }catch{try? fm.removeItem(at:new);throw error}
  // the picture of a video can be cut only at certain places; what is too much at the start stays out of sight here
  set(url,cut.from>0.02 ? cut.from...(cut.from+cut.length):nil)
 }
}
extension Notification.Name{static let trimmed=Notification.Name("Turnaround.trimmed")}
extension Player{
 /// Place, loop and marks of a song move with its beginning. Marks outside are kept; they come back when the trim is widened.
 static func shift(_ url:URL,by d:Double,into length:Double?){
  let store=UserDefaults.standard,practice=practiceKey(url),marks="tapeMarks."+url.standardizedFileURL.path
  if var s=store.array(forKey:practice) as? [Double],s.count==8{
   let end=length ?? .infinity
   s[0]=min(end,max(0,s[0]+d))
   if s[2]>=0{
    let lo=max(0,s[2]+d),hi=min(end,s[3]+d)
    if hi-lo>=0.1{s[2]=lo;s[3]=hi}else{s[2] = -1;s[3] = -1}
   }
   s[4]=1;s[5]=0
   store.set(s,forKey:practice)
  }
  if d != 0,let data=store.data(forKey:marks),var list=try? JSONDecoder().decode([TapeMark].self,from:data){
   for i in list.indices{list[i].time+=d}
   if let data=try? JSONEncoder().encode(list){store.set(data,forKey:marks)}
  }
 }
 /// Shows the whole file, with the two edges on it.
 func startTrim(_ url:URL,recent:String){
  guard !trimSaving else{return}
  loadFile(url.standardizedFileURL.resolvingSymlinksInPath(),autoplay:false,recent:recent,whole:true)
 }
 func moveTrim(_ r:ClosedRange<Double>,side:Int){
  trimming=r
  seek(side==0 ? r.lowerBound:max(r.lowerBound,r.upperBound-2)) // to hear how it begins, or how it ends
 }
 private var trimsNothing:Bool{trimming.map{$0.lowerBound<0.02 && $0.upperBound>duration-0.02} ?? true}
 func askTrim(){
  if isPlaying{toggle()}
  if trimsNothing{keepTrim()}else{trimAsking=true}
 }
 func cancelTrim(){
  guard let file,trimming != nil,!trimSaving else{return}
  loadFile(file,autoplay:false,fromStart:true,again:true)
 }
 /// Only here.
 func keepTrim(){
  guard let file,let r=trimming else{return}
  let was=Trim.of(file)?.lowerBound ?? 0,nothing=trimsNothing
  Player.shift(file,by:was-(nothing ? 0:r.lowerBound),into:nothing ? duration:r.upperBound-r.lowerBound)
  Trim.set(file,nothing ? nil:r)
  loadFile(file,autoplay:false,fromStart:true,again:true)
  NotificationCenter.default.post(name:.trimmed,object:nil)
 }
 /// In the file.
 func writeTrim(){
  guard let file,let r=trimming,!trimSaving else{return}
  if isPlaying{toggle()}
  let was=Trim.of(file)?.lowerBound ?? 0
  trimSaving=true
  DispatchQueue.global(qos:.userInitiated).async{
   let result=Result{try Trim.write(file,r)}
   DispatchQueue.main.async{
    self.trimSaving=false
    switch result{
    case .success:
     // another song may be on by now
     Player.shift(file,by:was-r.lowerBound,into:r.upperBound-r.lowerBound)
     if self.file==file{self.loadFile(file,autoplay:false,fromStart:true,again:true)}
     NotificationCenter.default.post(name:.trimmed,object:nil)
    case .failure(let error):self.trimProblem=error.localizedDescription
    }
   }
  }
 }
}
/// The two edges, what falls away, and the buttons.
struct TrimLayer:View{
 @ObservedObject var p:Player
 let range:ClosedRange<Double>
 let left:CGFloat,right:CGFloat,width:CGFloat,top:CGFloat,height:CGFloat
 let active:Int?
 let below:Bool
 static let tint=Color(hex:0xffd15c)
 var body:some View{
  let a=min(width,max(0,left)),b=min(width,max(0,right))
  ZStack(alignment:.topLeading){
   Group{
    Rectangle().fill(.black.opacity(0.66)).frame(width:a,height:height).offset(y:top)
    Rectangle().fill(.black.opacity(0.66)).frame(width:width-b,height:height).offset(x:b,y:top)
    Rectangle().fill(Self.tint).frame(width:max(0,b-a),height:2).offset(x:a,y:top)
    Rectangle().fill(Self.tint).frame(width:max(0,b-a),height:2).offset(x:a,y:top+height-2)
    ForEach(0..<2,id:\.self){side in
     let x=side==0 ? left:right
     if x>=0 && x<=width{
      UnevenRoundedRectangle(topLeadingRadius:side==0 ? 3:0,bottomLeadingRadius:side==0 ? 3:0,bottomTrailingRadius:side==1 ? 3:0,topTrailingRadius:side==1 ? 3:0)
      .fill(active==side ? .white:Self.tint).frame(width:8,height:height)
      .overlay(Capsule().fill(.black.opacity(0.6)).frame(width:2,height:min(22,height*0.35)))
      .offset(x:side==0 ? x-8:x,y:top)
     }
    }
   }.allowsHitTesting(false)
   HStack(spacing:8){
    if p.trimSaving{ProgressView().controlSize(.small);Text("Trimming the file…").foregroundStyle(ivory)}
    else{
     Button("Cancel"){p.cancelTrim()}.foregroundStyle(ivory).help("Leave the song as it was  (Esc)")
     Text(clock(range.lowerBound)+" – "+clock(range.upperBound)).monospacedDigit().foregroundStyle(Self.tint).fixedSize()
     Button{p.askTrim()}label:{Text("Done").foregroundStyle(.black.opacity(0.85)).padding(.horizontal,11).frame(height:18).background(Self.tint,in:RoundedRectangle(cornerRadius:4)).contentShape(Rectangle())}
    }
   }.buttonStyle(.plain).font(.system(size:11,weight:.semibold)).padding(.horizontal,9).frame(height:24)
   .background(.black.opacity(0.86),in:RoundedRectangle(cornerRadius:6)).fixedSize()
   .position(x:width/2,y:below ? top+height+13:top+height-17)
  }
 }
 private func clock(_ t:Double)->String{let v=Int((t*10).rounded());return String(format:"%d:%02d.%d",v/600,(v/10)%60,v%10)}
}
extension View{
 /// Asks where the trim should count, and says so if it did not work.
 func trimQuestions(_ p:Player)->some View{
  alert("Trim this song",isPresented:Binding(get:{p.trimAsking},set:{p.trimAsking=$0})){
   Button("In Turnaround Only"){p.keepTrim()}
   Button("Trim the File"){p.writeTrim()}
   Button("Cancel",role:.cancel){}
  }message:{
   Text("In Turnaround Only leaves the file as it is, and you can change the trim at any time.\n\nTrim the File makes the file itself shorter, for other apps too. The original goes to the Trash."+(p.hasFilm ? "\n\nIn other apps, a trimmed video may begin a few seconds earlier than here.":""))
  }
  .background{Color.clear.alert("Couldn’t trim the file",isPresented:Binding(get:{!p.trimProblem.isEmpty},set:{if !$0{p.trimProblem=""}})){Button("OK"){}}message:{Text(p.trimProblem)}}
 }
}
