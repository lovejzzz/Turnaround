import AVFoundation
import SwiftUI
import VideoToolbox

// The picture of a video. The sound comes from the same engine as every song, so speed, key, loops and scratching work as
// ever; the picture has no sound of its own and follows what is being heard.
final class Film{
 static let formats:Set<String>=["mp4","mov","m4v","3gp","mkv","webm"]
 let screen=AVPlayer(),aspect:CGFloat
 /// How far the picture's clock is ahead of the sound's: containers may start their sound a little late.
 private let lead:Double
 private let copy:URL?
 weak var view:NSView?
 private var seen=0.0
 init(_ item:AVPlayerItem,aspect:CGFloat,lead:Double,copy:URL?){
  self.aspect=aspect;self.lead=lead;self.copy=copy
  screen.isMuted=true;screen.automaticallyWaitsToMinimizeStalling=false;screen.actionAtItemEnd = .pause
  for t in item.tracks where t.assetTrack?.mediaType == .audio{t.isEnabled=false}
  screen.replaceCurrentItem(with:item)
 }
 func close(){
  closed=true;screen.pause();screen.replaceCurrentItem(with:nil)
  if let copy{try? FileManager.default.removeItem(at:copy)}
 }
 private var closed=false

 // MARK: following the sound
 private var seeking=false,wish:(Double,Bool)?,resting=Double.nan
 private var pace=0.0,cost=0.15        // speed it runs at; how long a jump takes, learned from the last ones
 private var slips=[Double]()
 private var now:Double{(screen.currentItem?.timebase).map{CMTimebaseGetTime($0).seconds} ?? screen.currentTime().seconds}
 private static func at(_ t:Double)->CMTime{CMTime(seconds:max(0,t),preferredTimescale:90000)}
 private static func host(_ s:Double)->CMTime{CMTimeAdd(CMClockGetTime(CMClockGetHostTimeClock()),CMTime(seconds:s,preferredTimescale:1_000_000))}
 private(set) var jumps=0
 /// Nothing is running: show this moment. `loose` while a hand is moving it.
 func rest(_ t:Double,loose:Bool){
  if pace != 0{pace=0;screen.pause()}
  guard !(abs(t-resting)<=0.0005) || wish != nil else{return} // resting may be no number at all
  if seeking{wish=(t,loose);return}
  wish=nil;resting=loose ? .nan:t;seeking=true
  let slack=loose ? CMTime(value:1,timescale:12):.zero
  screen.seek(to:Film.at(t+lead),toleranceBefore:slack,toleranceAfter:slack){[weak self] _ in DispatchQueue.main.async{
   guard let self,!self.closed else{return}
   self.seeking=false
   if self.pace==0,let (t,loose)=self.wish{self.wish=nil;self.rest(t,loose:loose)}
  }}
 }
 /// The sound is running at `rate`. `later(s)` is the moment that will be heard s seconds from now, loops included.
 func run(_ rate:Double,_ later:@escaping(Double)->Double){
  let clock=ProcessInfo.processInfo.systemUptime
  if view?.window?.occlusionState.contains(.visible) ?? true{seen=clock}
  guard clock-seen<2 else{if pace != 0{pace=0;screen.pause();resting = .nan};return} // nobody is looking
  guard !seeking,screen.currentItem?.status == .readyToPlay else{return}
  wish=nil;resting = .nan
  let t=later(0)+lead
  // where picture and sound will be by the time a jump could be over: this also sees the end of a loop coming
  let off=now+rate*cost-(later(cost)+lead)
  if pace==0 || abs(off)>max(0.25,0.35*rate){jump(rate,later);return}
  if pace != rate{pace=rate;slips=[];screen.setRate(Float(rate),time:Film.at(t),atHostTime:Film.host(0));return}
  // small differences: take the middle one of the last few readings, the sound card moves in steps
  slips.append(now-t);guard slips.count>=9 else{return}
  let slip=slips.sorted()[4];slips=[]
  if abs(slip)/rate>0.03{screen.setRate(Float(rate),time:Film.at(later(0)+lead),atHostTime:Film.host(0))}
 }
 private func jump(_ rate:Double,_ later:@escaping(Double)->Double){
  let begun=CACurrentMediaTime(),aim=later(cost)+lead,due=begun+cost
  if pace != 0{screen.pause()}
  pace=0;slips=[];seeking=true;jumps+=1
  screen.seek(to:Film.at(aim),toleranceBefore:.zero,toleranceAfter:.zero){[weak self] _ in DispatchQueue.main.async{
   guard let self,!self.closed else{return}
   self.seeking=false
   let took=CACurrentMediaTime()-begun;self.cost=min(1,max(0.05,took*1.25,self.cost*0.8))
   if self.wish != nil{let (t,loose)=self.wish!;self.wish=nil;self.rest(t,loose:loose);return}
   self.landed?(rate,aim,due)
  }}
 }
 /// Asked once a jump is over: go on only if the sound still does.
 var landed:((Double,Double,Double)->Void)?
 /// Starts at the moment the sound gets there, or at once a little further on if it was quicker.
 func start(_ rate:Double,_ aim:Double,_ due:Double,_ later:(Double)->Double){
  pace=rate;slips=[]
  let wait=due-CACurrentMediaTime()
  if wait>0{screen.setRate(Float(rate),time:Film.at(aim),atHostTime:Film.host(wait))}
  else{screen.setRate(Float(rate),time:Film.at(later(0)+lead),atHostTime:Film.host(0))}
 }

 // MARK: opening
 private struct Probe:Decodable{
  struct Stream:Decodable{let index:Int,codec_type:String?,codec_name:String?,start_time:String?,disposition:[String:Int]?}
  let streams:[Stream]
  var film:Stream?{streams.first{$0.codec_type=="video" && $0.disposition?["attached_pic"] != 1}}
  var sound:Stream?{streams.first{$0.codec_type=="audio"}}
 }
 private static func run(_ name:String,_ args:[String],_ note:(Process)->Void={_ in})->Data?{
  let p=Process(),out=Pipe();p.executableURL=tool(name);p.arguments=args
  p.standardOutput=out;p.standardError=FileHandle.nullDevice;p.standardInput=FileHandle.nullDevice
  do{try p.run()}catch{return nil}
  note(p);let data=out.fileHandleForReading.readDataToEndOfFile();p.waitUntilExit()
  return p.terminationStatus==0 ? data:nil
 }
 private static func probe(_ url:URL)->Probe?{
  run("ffprobe",["-v","error","-protocol_whitelist","file","-show_entries","stream=index,codec_type,codec_name,start_time:stream_disposition=attached_pic","-of","json",url.path]).flatMap{try? JSONDecoder().decode(Probe.self,from:$0)}
 }
 private static let decoders:Void={VTRegisterSupplementalVideoDecoderIfAvailable(kCMVideoCodecType_VP9);VTRegisterSupplementalVideoDecoderIfAvailable(kCMVideoCodecType_AV1)}()
 /// Is there a moving picture in the file, not just a cover? Takes a moment; not for the main thread.
 static func has(_ url:URL)->Bool{formats.contains(url.pathExtension.lowercased()) && probe(url)?.film != nil}
 private static func ready(_ url:URL) async->(AVPlayerItem,CGFloat)?{
  let asset=AVURLAsset(url:url,options:[AVURLAssetPreferPreciseDurationAndTimingKey:true])
  guard let playable=try? await asset.load(.isPlayable),playable,let track=try? await asset.loadTracks(withMediaType:.video).first,
  let (size,turn,good)=try? await track.load(.naturalSize,.preferredTransform,.isDecodable),good else{return nil}
  let box=CGRect(origin:.zero,size:size).applying(turn);guard box.width>0,box.height>0 else{return nil}
  _=try? await asset.load(.tracks,.duration)
  return (await AVPlayerItem(asset:asset),box.width/box.height)
 }
 /// macOS cannot open MKV or WebM, though it can show what is in them: then the picture is put into a file of the kind it
 /// opens, untouched. Only a picture it cannot show at all is converted. `wanted` stops the work when another song is loaded.
 static func open(_ url:URL,wanted:@escaping()->Bool) async->Film?{
  _=decoders
  guard let probe=probe(url),let film=probe.film else{return nil}
  func begins(_ s:Probe.Stream?)->Double{s?.start_time.flatMap(Double.init) ?? 0}
  let sound=begins(probe.sound)
  if let (item,aspect)=await ready(url){return await MainActor.run{Film(item,aspect:aspect,lead:sound,copy:nil)}}
  let copy=FileManager.default.temporaryDirectory.appendingPathComponent("Turnaround-"+UUID().uuidString+".mp4")
  let tag=film.codec_name=="hevc" ? ["-tag:v","hvc1"]:[]
  for how in [["-c:v","copy"]+tag,["-vf","scale='min(1920,iw)':-2","-c:v","h264_videotoolbox","-b:v","12M","-pix_fmt","yuv420p"]]{
   guard wanted() else{break}
   let done=run("ffmpeg",["-nostdin","-v","error","-y","-protocol_whitelist","file","-i",url.path,"-map","0:\(film.index)","-an","-sn","-dn"]+how+["-f","mp4",copy.path]){p in
    Thread.detachNewThread{while p.isRunning{if !wanted(){p.terminate()};Thread.sleep(forTimeInterval:0.1)}}
   } != nil
   if done,wanted(),let (item,aspect)=await ready(copy){
    let moved=begins(Self.probe(copy)?.film)-begins(film)
    return await MainActor.run{Film(item,aspect:aspect,lead:sound+moved,copy:copy)}
   }
  }
  try? FileManager.default.removeItem(at:copy);return nil
 }
}

/// Where the picture is shown: all of it, whatever its shape.
struct Projection:NSViewRepresentable{
 let film:Film
 final class Wall:NSView{
  let picture=AVPlayerLayer()
  override init(frame:NSRect){super.init(frame:frame);wantsLayer=true;picture.videoGravity = .resizeAspect;picture.actions=["bounds":NSNull(),"position":NSNull()];layer?.addSublayer(picture)}
  required init?(coder:NSCoder){fatalError()}
  override func hitTest(_ point:NSPoint)->NSView?{nil}
  override func layout(){super.layout();CATransaction.begin();CATransaction.setDisableActions(true);picture.frame=bounds;CATransaction.commit()}
 }
 func makeNSView(context:Context)->Wall{Wall(frame:.zero)}
 func updateNSView(_ v:Wall,context:Context){if v.picture.player !== film.screen{v.picture.player=film.screen};film.view=v}
 static func dismantleNSView(_ v:Wall,coordinator:()){v.picture.player=nil}
}
/// Where a song that is edited has nothing, its picture has nothing either.
private struct Dark:View{
 @ObservedObject var player:Player
 @ObservedObject var head:Head
 var body:some View{Color.black.opacity(player.quiet ? 1:0).allowsHitTesting(false)}
}
/// The banner, or the video while one is loaded: at the right, as high as the box, with the logo in the dark beside it.
struct Screen<Banner:View,Logo:View>:View{
 let player:Player
 let banner:Banner
 let logo:(Bool)->Logo // with its writing, or the mark alone
 @State private var showing=false
 @State private var film:Film?
 @State private var still:NSImage?
 @Environment(\.accessibilityReduceMotion) private var reduced
 private var aspect:CGFloat{
  if let a=film?.aspect,a>0{return a}
  if let s=still?.size,s.width>0,s.height>0{return s.width/s.height}
  return 16/9
 }
 var body:some View{
  ZStack{
   if showing{
    GeometryReader{box in
     let w=min(box.size.width,box.size.height*aspect),room=box.size.width-w
     ZStack(alignment:.trailing){
      Color.black
      ZStack{
       if film==nil,let still{Image(nsImage:still).resizable().scaledToFit()}
       if let film{Projection(film:film)}
       Dark(player:player,head:player.head)
      }.frame(width:w,height:min(box.size.height,w/aspect)).part("film")
      .overlay(alignment:.leading){ // it comes out of the dark, like the banners
       if room>8{LinearGradient(colors:[.black,.clear],startPoint:.leading,endPoint:.trailing).frame(width:min(26,w*0.06))}
      }
     }.frame(width:box.size.width,height:box.size.height).clipped()
     .contentShape(Rectangle()).onTapGesture{player.toggle()}
     .help("Click to play or pause").accessibilityElement().accessibilityLabel("Video").accessibilityAddTraits(.isButton).accessibilityAction{player.toggle()}
     .overlay(alignment:.leading){if room>=78{logo(room>=262).part("logo").padding(.leading,14)}}
    }.transition(.opacity)
   }else{banner.transition(.opacity)}
  }.animation(reduced ? nil:.easeInOut(duration:0.24),value:showing)
  .onReceive(player.$hasFilm.removeDuplicates()){showing=$0}.onReceive(player.$film){film=$0}.onReceive(player.$image){still=$0}
 }
}
