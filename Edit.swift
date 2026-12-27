import SwiftUI
import AVFoundation

/// A part of the file, in seconds of the file.
struct Piece:Equatable{
 var from:Double,to:Double
 var still=false // a gap that stays in the finished song, as silence
 var length:Double{to-from}
 static let least=0.1
}
/// The pieces that make up a song, one after the other: tells where in the file a moment of the song is, and back.
struct Cuts:Equatable{
 var pieces:[Piece]
 /// Parts of the file that are cut away and that the tape does not even show as grey any more. No piece reaches into them.
 var closed=[Piece]()
 static let all=Cuts(pieces:[Piece(from:0,to:.infinity)])
 var total:Double{pieces.reduce(0){$0+$1.length}}
 /// Moments before the beginning and after the end count on from there.
 func source(_ t:Double)->Double{
  var left=t
  for (i,p) in pieces.enumerated(){if left<p.length || i==pieces.count-1{return p.from+left};left-=p.length}
  return t
 }
 func song(_ s:Double)->Double?{
  var before=0.0
  for p in pieces{if s>=p.from-0.0005,s<=p.to+0.0005{return before+min(p.length,max(0,s-p.from))};before+=p.length}
  return nil
 }
 /// The nearest that is left: of something cut away, the place where it was.
 func near(_ s:Double)->Double{
  if let t=song(s){return t}
  var before=0.0
  for p in pieces{if p.from>s{return before};before+=p.length}
  return before
 }
 // MARK: the tape: the file without what is closed up
 func tape(_ s:Double)->Double{s-closed.reduce(0){$0+min($1.length,max(0,s-$1.from))}}
 func file(_ t:Double)->Double{closed.sorted{$0.from<$1.from}.reduce(t){$0>=$1.from ? $0+$1.length:$0}}
 /// What is cut away before piece i, or after the last one.
 func gap(_ i:Int,_ whole:Double)->Piece{Piece(from:i>0 ? pieces[i-1].to:0,to:i<pieces.count ? pieces[i].from:whole)}
 /// Takes the grey away before piece i, so that what is left closes up.
 func close(_ i:Int,_ whole:Double)->Cuts{
  var c=self;let g=gap(i,whole)
  c.closed.removeAll{$0.from>=g.from-0.0005 && $0.to<=g.to+0.0005};c.closed.append(g)
  return c
 }
 // MARK: changing them
 /// Moves one edge of a piece. What was cut away can be brought back up to where the next piece begins.
 func edge(_ i:Int,_ side:Int,_ d:Double,_ whole:Double)->Cuts{
  var c=self;let p=pieces[i]
  if side==0{
   let floor=max(i>0 && pieces[i-1].to<=p.from+0.0005 ? pieces[i-1].to:0,closed.map(\.to).filter{$0<=p.from+0.0005}.max() ?? 0)
   c.pieces[i].from=max(min(floor,p.from),min(p.to-Piece.least,p.from+d))
  }else{
   let roof=min(i<pieces.count-1 && pieces[i+1].from>=p.to-0.0005 ? pieces[i+1].from:whole,closed.map(\.from).filter{$0>=p.to-0.0005}.min() ?? whole)
   c.pieces[i].to=min(max(roof,p.to),max(p.from+Piece.least,p.to+d))
  }
  return c
 }
 /// The piece keeps its length and moves along the file by d, as far as its neighbours let it.
 func slip(_ i:Int,_ d:Double,_ whole:Double)->Cuts{
  var c=self;let p=pieces[i]
  let lo=max(i>0 ? min(pieces[i-1].to,p.from):0,min(p.from,closed.map(\.to).filter{$0<=p.from+0.0005}.max() ?? 0))
  let hi=min(i<pieces.count-1 ? max(pieces[i+1].from,p.to):max(whole,p.to),max(p.to,closed.map(\.from).filter{$0>=p.to-0.0005}.min() ?? .infinity))
  let d=max(lo-p.from,min(hi-p.to,d))
  c.pieces[i]=Piece(from:p.from+d,to:p.to+d)
  return c
 }
 /// Cuts at a moment of the file, unless it is in the grey or too near to an edge.
 func split(_ s:Double)->Cuts?{
  guard let i=pieces.firstIndex(where:{s-$0.from>=Piece.least && $0.to-s>=Piece.least}) else{return nil}
  var c=self;let p=pieces[i];c.pieces.replaceSubrange(i...i,with:[Piece(from:p.from,to:s),Piece(from:s,to:p.to)]);return c
 }
 /// Whether a moment of the file can be heard.
 func hears(_ s:Double)->Bool{pieces.contains{!$0.still && s>=$0.from && s<$0.to}}
 func shut(_ s:Double)->Bool{closed.contains{s>$0.from+0.0005 && s<$0.to-0.0005}}
 /// The tape from its beginning to its end: the pieces and, silent, the grey between them.
 private func reel(_ whole:Double)->[Piece]{
  var out=[Piece](),at=0.0
  func grey(_ to:Double){
   for c in closed.sorted(by:{$0.from<$1.from}) where c.to>at && c.from<to{still(c.from);at=max(at,c.to)}
   still(to)
  }
  func still(_ to:Double){
   guard to>at else{return}
   if to-at>=0.01{out.append(Piece(from:at,to:to,still:true))}
   else if let l=out.last,!l.still,abs(l.to-at)<0.0005{out[out.count-1].to=to} // too short to fade out and in
   else{out.append(Piece(from:at,to:to))}
   at=to
  }
  for p in pieces{grey(p.from);out.append(p);at=p.to}
  grey(whole)
  return out
 }
 /// The finished song with its gaps: the grey between two pieces becomes silence. What is cut off at the ends is not a gap.
 func filled(_ whole:Double)->Cuts{
  var all=reel(whole)
  while all.first?.still==true{all.removeFirst()}
  while all.last?.still==true{all.removeLast()}
  return Cuts(pieces:all)
 }
 var hasGaps:Bool{pieces.contains{$0.still}}
 /// Whether nothing is heard at a moment of the song.
 func rests(_ t:Double)->Bool{let s=source(t);return pieces.contains{$0.still && s>=$0.from && s<$0.to} && !hears(s)}
 /// The same to be edited again: the gaps are grey, and what was closed up stays closed.
 func opened()->Cuts{
  guard hasGaps else{return self}
  var c=Cuts(pieces:pieces.filter{!$0.still})
  for (a,b) in zip(pieces,pieces.dropFirst()) where b.from-a.to>0.0005{c.closed.append(Piece(from:a.to,to:b.from))}
  return c
 }
 // MARK: the sound
 enum Step{case part(AVAudioFramePosition,AVAudioFrameCount),mix(AVAudioPCMBuffer)}
 /// What has to be played from a frame of the song on. Where two pieces meet that do not follow each other in the file, one
 /// fades into the other within 10 ms, or it would click. With `tape`, the length of the file, the grey is played too, as silence.
 func steps(_ f:AVAudioFile,from start:AVAudioFramePosition=0,tape whole:Double?=nil)->[Step]{
  let hz=f.processingFormat.sampleRate,half=AVAudioFramePosition(hz*0.005)
  let parts=(whole.map(reel) ?? pieces).map{p->(AVAudioFramePosition,AVAudioFramePosition,Bool) in
   let a=AVAudioFramePosition((p.from*hz).rounded());return (a,min(f.length,AVAudioFramePosition((min(p.to*hz,Double(f.length))).rounded())),p.still)}
  var out=[Step](),at=AVAudioFramePosition(0)
  let second=AVAudioFramePosition(hz),nothing=Cuts.silence(f,second)
  func add(_ a:AVAudioFramePosition,_ b:AVAudioFramePosition,_ still:Bool){ // frames of the file; `at` is where they come in the song
   let skip=max(0,start-at);at+=b-a
   if still{
    var left=b-a-skip
    while left>0{if let s=left>=second ? nothing:Cuts.silence(f,left){out.append(.mix(s))};left-=second}
   }else if a+skip<b{out.append(.part(a+skip,AVAudioFrameCount(b-a-skip)))}
  }
  for (i,p) in parts.enumerated() where p.1>p.0{
   let joinsBefore=i>0 && (parts[i-1].1 != p.0 || parts[i-1].2 != p.2),joinsAfter=i<parts.count-1 && (parts[i+1].0 != p.1 || parts[i+1].2 != p.2)
   add(p.0+(joinsBefore ? half:0),p.1-(joinsAfter ? half:0),p.2)
   if joinsAfter{
    let skip=max(0,start-at);at+=2*half
    if skip<2*half,let b=Cuts.blend(f,p.2 ? nil:p.1-half,parts[i+1].2 ? nil:parts[i+1].0-half,2*half,skip){out.append(.mix(b))}
   }
  }
  return out
 }
 private static func silence(_ f:AVAudioFile,_ n:AVAudioFramePosition)->AVAudioPCMBuffer?{
  guard let b=AVAudioPCMBuffer(pcmFormat:f.processingFormat,frameCapacity:AVAudioFrameCount(n)),let x=b.floatChannelData else{return nil}
  b.frameLength=AVAudioFrameCount(n)
  for c in 0..<Int(f.processingFormat.channelCount){x[c].update(repeating:0,count:Int(n))}
  return b
 }
 private static func blend(_ f:AVAudioFile,_ a:AVAudioFramePosition?,_ b:AVAudioFramePosition?,_ n:AVAudioFramePosition,_ skip:AVAudioFramePosition)->AVAudioPCMBuffer?{
  func read(_ from:AVAudioFramePosition?)->[[Float]]{ // silence where the file has nothing
   var out=[[Float]](repeating:[Float](repeating:0,count:Int(n)),count:Int(f.processingFormat.channelCount))
   guard let from else{return out}
   let lo=max(0,from),hi=min(f.length,from+n)
   guard hi>lo,let buf=AVAudioPCMBuffer(pcmFormat:f.processingFormat,frameCapacity:AVAudioFrameCount(hi-lo)) else{return out}
   f.framePosition=lo
   guard (try? f.read(into:buf,frameCount:AVAudioFrameCount(hi-lo))) != nil,let x=buf.floatChannelData else{return out}
   for c in out.indices{for k in 0..<Int(buf.frameLength){out[c][Int(lo-from)+k]=x[c][k]}}
   return out
  }
  let old=read(a),new=read(b),count=Int(n-skip)
  guard count>0,let mix=AVAudioPCMBuffer(pcmFormat:f.processingFormat,frameCapacity:AVAudioFrameCount(count)),let x=mix.floatChannelData else{return nil}
  mix.frameLength=AVAudioFrameCount(count)
  for c in old.indices{for k in 0..<count{
   let j=k+Int(skip),phase=Float.pi/2*(Float(j)+0.5)/Float(n)
   x[c][k]=old[c][j]*cos(phase)+new[c][j]*sin(phase)
  }}
  return mix
 }
 /// Puts the pieces into a file of their own, to the sample.
 func render(_ whole:AVAudioFile)->URL?{
  let format=whole.processingFormat,out=fm.temporaryDirectory.appendingPathComponent("Turnaround-"+UUID().uuidString+".caf"),steps=steps(whole)
  guard !steps.isEmpty,let buffer=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:65536) else{return nil}
  do{
   let file=try AVAudioFile(forWriting:out,settings:format.settings,commonFormat:format.commonFormat,interleaved:format.isInterleaved)
   for step in steps{
    switch step{
    case .mix(let b):try file.write(from:b)
    case .part(let from,let count):
     whole.framePosition=from;var left=count
     while left>0{
      try whole.read(into:buffer,frameCount:min(65536,left))
      guard buffer.frameLength>0 else{break}
      try file.write(from:buffer);left-=min(left,buffer.frameLength)
     }
    }
   }
   return out
  }catch{try? fm.removeItem(at:out);return nil}
 }
}

// Editing a song: either only here, where the file stays whole and the player puts the pieces together, or in the file itself.
enum Edit{
 private static func plain(_ url:URL)->URL{url.standardizedFileURL.resolvingSymlinksInPath()}
 private static func key(_ url:URL)->String{"edit."+plain(url).path}
 private static func aside(_ url:URL)->String{"editMarks."+plain(url).path}
 private static func size(_ url:URL)->Double{((try? fm.attributesOfItem(atPath:plain(url).path))?[.size] as? Double) ?? -1}
 /// The pieces that count as the song; a silent gap is written backwards. A file of another size is another file.
 static func of(_ url:URL)->Cuts?{
  let d=UserDefaults.standard
  if let s=d.array(forKey:key(url)) as? [Double],s.count>=3,s.count%2==1,s[0]==size(url){
   let c=Cuts(pieces:stride(from:1,to:s.count,by:2).map{s[$0]>s[$0+1] ? Piece(from:s[$0+1],to:s[$0],still:true):Piece(from:s[$0],to:s[$0+1])})
   return c.pieces.allSatisfy{$0.from>=0 && $0.length>=($0.still ? 0:Piece.least-0.0005)} ? c:nil
  }
  // 1.68 knew one piece only
  guard let s=d.array(forKey:"trim."+plain(url).path) as? [Double],s.count==3,s[0]>=0,s[1]-s[0]>=Piece.least,s[2]==size(url) else{return nil}
  return Cuts(pieces:[Piece(from:s[0],to:s[1])])
 }
 static func set(_ url:URL,_ cuts:Cuts?){
  let d=UserDefaults.standard
  d.removeObject(forKey:"trim."+plain(url).path)
  if let cuts{d.set([size(url)]+cuts.pieces.flatMap{$0.still ? [$0.to,$0.from]:[$0.from,$0.to]},forKey:key(url))}else{d.removeObject(forKey:key(url))}
 }
 /// Place, loop and marks go where their sound goes. Marks on what is cut away are put aside and come back with it.
 /// `copy`: a new file made from this one gets them, and here nothing changes.
 static func move(_ url:URL,from old:Cuts,to new:Cuts,copy:URL?=nil){
  let url=plain(url),target=copy.map(plain) ?? url,d=UserDefaults.standard
  if var s=d.array(forKey:Player.practiceKey(url)) as? [Double],s.count==8{
   s[0]=new.near(old.source(s[0]))
   if s[2]>=0{
    let lo=new.near(old.source(s[2])),hi=new.near(old.source(s[3]-0.0001))+0.0001
    if hi-lo>=0.1{s[2]=lo;s[3]=hi}else{s[2] = -1;s[3] = -1}
   }
   s[4]=1;s[5]=0
   d.set(s,forKey:Player.practiceKey(target))
  }
  let all=marks(url,old)
  var on=[TapeMark](),off=[TapeMark]()
  for m in all{var m=m;if let t=new.song(m.time){m.time=t;on.append(m)}else{off.append(m)}}
  store(on,"tapeMarks."+target.path);store(copy==nil ? off:[],aside(target))
 }
 private static func store(_ list:[TapeMark],_ key:String){
  if list.isEmpty{UserDefaults.standard.removeObject(forKey:key)}
  else if let data=try? JSONEncoder().encode(list){UserDefaults.standard.set(data,forKey:key)}
 }
 /// All marks of a file at their places in the file, also those on what is cut away.
 static func marks(_ url:URL,_ cuts:Cuts)->[TapeMark]{
  let url=plain(url)
  func read(_ key:String)->[TapeMark]{UserDefaults.standard.data(forKey:key).flatMap{try? JSONDecoder().decode([TapeMark].self,from:$0)} ?? []}
  let on=read("tapeMarks."+url.path).map{m->TapeMark in var m=m;m.time=cuts.source(m.time);return m}
  return on+read(aside(url)).filter{m in !on.contains{$0.id==m.id}}
 }
 /// All marks of a file, at their places in the file, as they are after a change to them.
 static func keep(_ url:URL,_ list:[TapeMark]){
  let url=plain(url),cuts=of(url) ?? .all
  var on=[TapeMark](),off=[TapeMark]()
  for m in list{var m=m;if let t=cuts.song(m.time){m.time=t;on.append(m)}else{off.append(m)}}
  store(on,"tapeMarks."+url.path);store(off,aside(url))
 }
 /// The file goes away, so what is known about it counts from its beginning again.
 static func forget(_ url:URL,_ cuts:Cuts?){
  if let cuts{move(url,from:cuts,to:.all)}
  set(url,nil)
 }
 private struct Cut:Decodable{let file:String,from:Double,length:Double}
 private struct Trouble:LocalizedError{let errorDescription:String?}
 struct Stopped:Error{}
 private static let gate=NSLock()
 private static var worker:Process?,stopped=false
 /// Gives up writing. The song stays as it was, and nothing half done is left behind.
 static func stop(){gate.lock();stopped=true;worker?.terminate();gate.unlock()}
 private static func run(_ p:Process) throws{
  gate.lock();defer{gate.unlock()}
  if stopped{throw Stopped()}
  try p.run();worker=p
 }
 private static func ended(_ p:Process) throws{
  p.waitUntilExit();gate.lock();defer{gate.unlock()};worker=nil
  if stopped{throw Stopped()}
 }
 /// All of the sound as it is played: from the file itself or, where the system cannot read it, from a copy.
 private static func sound(_ url:URL) throws->(AVAudioFile,URL?){
  if let f=try? AVAudioFile(forReading:url),f.length>0{return (f,nil)}
  let copy=fm.temporaryDirectory.appendingPathComponent("Turnaround-"+UUID().uuidString+".caf"),p=Process()
  p.executableURL=tool("ffmpeg")
  p.arguments=["-nostdin","-v","error","-protocol_whitelist","file,pipe","-i",url.path,"-map","0:a:0","-vn","-c:a","pcm_f32le",copy.path]
  do{
   try run(p);try ended(p)
   return (try AVAudioFile(forReading:copy),copy)
  }catch{try? fm.removeItem(at:copy);throw error}
 }
 /// “Song (Edit)” beside “Song”, and a number if there is one already.
 private static func beside(_ url:URL,_ suffix:String)->(URL,String){
  var stem=url.deletingPathExtension().lastPathComponent
  if let r=stem.range(of:#" \(Edit( \d+)?\)$"#,options:.regularExpression){stem.removeSubrange(r)}
  while stem.utf8.count>225{stem.removeLast()}
  var n=1
  while true{
   let label=n==1 ? "(Edit)":"(Edit \(n))",to=url.deletingLastPathComponent().appendingPathComponent(stem+" "+label+suffix)
   if !fm.fileExists(atPath:to.path){return (to,label)}
   n+=1
  }
 }
 /// Pictures cannot be written to WebM here.
 static func fixed(_ url:URL,film:Bool,_ c:Cuts)->Bool{film && c.pieces.count>1 && url.pathExtension.lowercased()=="webm"}
 /// Writes the pieces to a file beside the old one. It either becomes a song of its own, or the old one goes to the Trash and
 /// it takes its place. One piece is copied out as it is; several are put together, and what is not lossless is made again once.
 static func write(_ url:URL,_ cuts:Cuts,film:Bool,new asNew:Bool) throws->URL{
  let url=plain(url),one=cuts.pieces.count==1,ending=url.pathExtension.isEmpty ? "":"."+url.pathExtension
  let suffix=fixed(url,film:film,cuts) ? ".mkv":ending,(target,label)=asNew ? beside(url,suffix):(url,"")
  gate.lock();stopped=false;gate.unlock()
  var spare=[URL]();defer{for u in spare{try? fm.removeItem(at:u)}}
  let p=Process(),out=Pipe()
  p.executableURL=runtime
  var args=["-I",Bundle.main.path(forResource:"library",ofType:"py")!]
  if one{args+=["--trim",url.path,String(cuts.pieces[0].from),String(cuts.pieces[0].to)]}
  else{
   let (whole,copy)=try sound(url);if let copy{spare.append(copy)}
   guard let mixed=cuts.render(whole) else{throw Trouble(errorDescription:"The song could not be put together. Nothing was changed.")}
   spare.append(mixed)
   args+=["--make",url.path,mixed.path,cuts.pieces.map{$0.still ? "\($0.to),\($0.from)":"\($0.from),\($0.to)"}.joined(separator:","),suffix]
  }
  p.arguments=args+(asNew ? [label]:[])
  p.standardOutput=out;p.standardError=FileHandle.nullDevice;p.standardInput=FileHandle.nullDevice
  try run(p)
  let data=out.fileHandleForReading.readDataToEndOfFile();try ended(p)
  guard p.terminationStatus==0,let cut=try? JSONDecoder().decode(Cut.self,from:data) else{throw Trouble(errorDescription:"The file could not be written. Nothing was changed.")}
  let made=URL(fileURLWithPath:cut.file)
  do{
   if asNew{try fm.moveItem(at:made,to:target)}
   else{
    if let born=(try? fm.attributesOfItem(atPath:url.path))?[.creationDate]{try? fm.setAttributes([.creationDate:born],ofItemAtPath:made.path)} // keeps its place in the library
    var old:NSURL?
    try fm.trashItem(at:url,resultingItemURL:&old)
    do{try fm.moveItem(at:made,to:url)}catch{if let old{try? fm.moveItem(at:old as URL,to:url)};throw error}
   }
  }catch{try? fm.removeItem(at:made);throw error}
  // the picture of a video can be cut only at certain places unless it is made again; what is too much at the start stays out of sight here
  set(target,cut.from>0.02 ? Cuts(pieces:[Piece(from:cut.from,to:cut.from+cut.length)]):nil)
  return target
 }
 static func dropAside(_ url:URL){UserDefaults.standard.removeObject(forKey:aside(url))}
}
/// A cut at a moment of the file. Each one is another, also at the same place.
struct Slash:Equatable{let id=UUID();let at:Double}
/// How things stood before a change.
struct EditStep{let cuts:Cuts,marks:[TapeMark];var naming:UUID?=nil}
extension Notification.Name{static let edited=Notification.Name("Turnaround.edited")}
extension Player{
 /// The whole file is on, with its pieces. In the small window only where the song begins and ends can be changed.
 func startEdit(_ url:URL,recent:String){
  guard !editSaving else{return}
  let url=url.standardizedFileURL.resolvingSymlinksInPath()
  if edit != nil,file==url{return} // it is being edited already
  loadFile(url.standardizedFileURL.resolvingSymlinksInPath(),autoplay:false,recent:recent,whole:true)
 }
 /// The length of the picture of the tape: while editing it is the whole file, but for the grey that was taken away.
 var axis:Double{edit.map{$0.tape(editWhole)} ?? duration}
 /// Where on it the pin is.
 var pin:Double{axis>0 ? min(axis,at)/axis:0}
 /// The pin is in the grey, where nothing is heard or seen.
 var quiet:Bool{edit.map{!$0.hears($0.file(at))} ?? cuts?.rests(at) ?? false}
 var canCut:Bool{edit.map{$0.split($0.file(at)) != nil} ?? false}
 var fullEdit:Bool{edit != nil && studio && !editSaving}
 /// `listen`: a moment of the file, an edge that was moved. What is around it is played, of the grey only a little.
 /// Everywhere here `at` and `duration` count along the tape, grey and all.
 func change(_ new:Cuts,record:Bool=true,listen edge:Double?=nil,pin place:Double?=nil){
  guard let old=edit else{return}
  if isPlaying{tick()}
  let s=old.file(at)
  if record,new != old{editPast.append(EditStep(cuts:old,marks:editMarks));if editPast.count>200{editPast.removeFirst()}}
  halt();edit=new;duration=new.tape(editWhole);editGap=nil
  if let n=editPick,n>=new.pieces.count{editPick=nil}
  if let edge{
   let t=new.tape(edge)
   listen(max(0,t-(new.hears(new.file(t-0.05)) ? 2:0.5)),min(duration-0.03,t+(new.hears(new.file(t+0.05)) ? 2:0.5)),then:t)
  }else{seek(place ?? new.tape(s))}
 }
 /// At the pin, or at another moment of the file; the pin stays where it is.
 func splitEdit(at place:Double?=nil){
  guard fullEdit,let c=edit,let new=c.split(place ?? c.file(at)) else{return}
  let s=place ?? c.file(at),run=isPlaying
  slashed=Slash(at:s);editPick=new.pieces.firstIndex{$0.from==s};change(new);if run{begin()}
 }
 /// The chosen piece turns grey; a grey part that is chosen goes away altogether.
 func deletePiece(){
  if fullEdit,let c=edit,let g=editGap,g<=c.pieces.count{change(c.close(g,editWhole));return}
  guard fullEdit,let c=edit,let i=editPick,c.pieces.count>1,c.pieces.indices.contains(i) else{return}
  var new=c;new.pieces.remove(at:i);editPick=nil
  change(new,pin:new.tape(c.pieces[i].from))
 }
 func undoEdit(){
  guard edit != nil,!editSaving,let last=editPast.popLast(),let file else{return}
  if last.marks != editMarks{editMarks=last.marks;Edit.keep(file,editMarks)}
  if last.cuts != edit{editPick=nil;change(last.cuts,record:false)}
 }
 /// The whole song again, as before it was ever cut. It can be undone like everything else; marks stay.
 func resetEdit(){
  guard edit != nil,!editSaving,canReset else{return}
  editPick=nil;change(Cuts(pieces:[Piece(from:0,to:editWhole)]))
 }
 var canReset:Bool{edit.map{$0.pieces.count>1 || !$0.closed.isEmpty} == true || !editsNothing}
 private var editsNothing:Bool{edit.map{c in c.pieces.count==1 && c.pieces[0].from<0.02 && c.pieces[0].to>editWhole-0.02} ?? true}
 /// Splits with nothing taken out between them are no cuts.
 private static func joined(_ c:Cuts)->Cuts{
  var out=[Piece]()
  for p in c.pieces{if let l=out.last,l.still==p.still,abs(l.to-p.from)<0.0005{out[out.count-1].to=p.to}else{out.append(p)}}
  return Cuts(pieces:out)
 }
 func askEdit(){
  guard let c=edit else{return}
  if isPlaying{toggle()}
  if editsNothing{keepEdit()}else{editAsking=true}
 }
 func cancelEdit(){
  guard let file,edit != nil,!editSaving else{return}
  loadFile(file,autoplay:false,fromStart:true,again:true)
 }
 /// Only here.
 func keepEdit(){
  guard let file,storeEdit() else{return}
  loadFile(file,autoplay:false,fromStart:true,again:true)
 }
 /// Another song is asked for, or the app is quit, before Done was pressed: what was done is kept here, not lost.
 func leaveEdit(){if let edit,!editSaving,editPast.contains(where:{$0.cuts != edit}),let file,fm.fileExists(atPath:file.path){_=storeEdit()}}
 private func storeEdit()->Bool{
  guard let file,let c=edit else{return false}
  let whole=Cuts(pieces:[Piece(from:0,to:editWhole)]),plain=Player.joined(c),done=closeGaps ? c:c.filled(editWhole)
  let nothing=plain.pieces.count==1 && plain.pieces[0].from<0.02 && plain.pieces[0].to>editWhole-0.02
  Edit.move(file,from:Edit.of(file) ?? .all,to:nothing ? whole:done)
  Edit.set(file,nothing ? nil:done)
  NotificationCenter.default.post(name:.edited,object:nil)
  return true
 }
 var editJoined:Cuts?{edit.map{Player.joined(closeGaps ? $0:$0.filled(editWhole))}}
 var editGaps:Bool{edit?.filled(editWhole).hasGaps == true}
 /// In the file, or in a new one beside it.
 func writeEdit(new asNew:Bool=false){
  guard let file,let c=editJoined,!editSaving else{return}
  if isPlaying{toggle()}
  let was=Edit.of(file) ?? .all,film=hasFilm
  editSaving=true
  DispatchQueue.global(qos:.userInitiated).async{
   let result=Result{try Edit.write(file,c,film:film,new:asNew)}
   DispatchQueue.main.async{
    self.editSaving=false
    switch result{
    case .success(let made):
     Edit.move(file,from:was,to:c,copy:asNew ? made:nil)
     if !asNew{Edit.dropAside(file)}
     // another song may be on by now
     if self.file==file{
      let home=folder.standardizedFileURL.resolvingSymlinksInPath().path+"/"
      self.loadFile(made,autoplay:false,fromStart:true,recent:made.path.hasPrefix(home) ? String(made.path.dropFirst(home.count)):nil,again:true)
     }
     NotificationCenter.default.post(name:.edited,object:nil)
    case .failure(let error):if !(error is Edit.Stopped){self.editProblem=error.localizedDescription}
    }
   }
  }
 }
}
extension View{
 /// Asks where the change should count, and says so if it did not work.
 func editQuestions(_ p:Player)->some View{modifier(EditQuestions(p:p))}
}
private struct EditQuestions:ViewModifier{
 @ObservedObject var p:Player
 private var answers:[Ask.Answer]{
  guard let file=p.file,let c=p.editJoined else{return []}
  let slow=p.hasFilm && c.pieces.count>1 ? ". The picture is made again, which can take a while":""
  var out:[Ask.Answer]=[
   .init(title:"In Turnaround Only",kind:.main,help:"The file stays as it is, and you can change the edit at any time"){p.keepEdit()},
   .init(title:"Save as New File",help:"A second song beside this one"+slow){p.writeEdit(new:true)}]
  if !Edit.fixed(file,film:p.hasFilm,c){out.append(.init(title:"Overwrite the File",help:"Changes the file for other apps too. The original goes to the Trash"+slow){p.writeEdit()})}
  return out
 }
 func body(content:Content)->some View{
  content
  .ask($p.editAsking,(p.editJoined?.pieces.count ?? 1)>1 ? "Save Edit":"Save Trim",answers,
   check:p.editGaps ? .init(title:"Close gaps",on:"Cut-out parts are skipped",off:"Cut-out parts stay as silence",value:$p.closeGaps):nil)
  .tell(Binding(get:{!p.editProblem.isEmpty},set:{if !$0{p.editProblem=""}}),"Couldn’t write the file",note:p.editProblem)
 }
}
