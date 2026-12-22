import AVFoundation
import AppKit
import SwiftUI
import VideoToolbox

extension Notification.Name{static let styleFilmChosen=Notification.Name("Turnaround.styleFilmChosen")}
// Hardware id -> scene id. Reapplying a style also cues its scene.
let styleFilms=[6:14,7:21,8:7,9:3,10:2,11:20,12:12,13:13,14:16,15:1,1:6,3:5]
let playlist=titles.keys.sorted().filter{Bundle.main.url(forResource:String($0+1),withExtension:"mp4",subdirectory:"loops") != nil}
func validFilm(_ id:Int)->Int{playlist.contains(id) ? id:(playlist.first ?? 1)}
func rotation(_ excluded:Int)->[Int]{playlist.filter{excluded & (1 << $0) == 0}}
struct Cinema:NSViewRepresentable {
 let selection:Int
 let automatic:Bool
 var excluded=0
 var cue=0
 var changed:(Int)->Void={_ in}
 func makeNSView(context:Context)->Showcase{Showcase(frame:.zero)}
 func updateNSView(_ view:Showcase,context:Context){view.changed=changed;view.select(selection,automatic,excluded,cue:cue)}
 static func dismantleNSView(_ view:Showcase,coordinator:()){view.shutdown()}
}

final class Reel {
 let frame=CALayer()
 let screen=AVPlayerLayer()
 let queue=AVQueuePlayer()
 var readiness:NSKeyValueObservation?
 var announced=false
 let number:Int
 var loop:AVPlayerLooper?
 init(_ id:Int){
 number=id
 // Gallery artwork has different framing. Use the actual first frame at startup.
 if let url=Bundle.main.url(forResource:String(id),withExtension:"png",subdirectory:"posters"){
 frame.contents=NSImage(contentsOf:url)
 }
 frame.contentsGravity = .resizeAspectFill;frame.masksToBounds=true
 for layer in [frame,screen]{
 layer.actions=["position":NSNull(),"bounds":NSNull(),"contents":NSNull(),"opacity":NSNull(),"transform":NSNull()]
 }
 guard let url=Bundle.main.url(forResource:String(id+1),withExtension:"mp4",subdirectory:"loops") else{return}
 queue.isMuted=true;queue.volume=0
 loop=AVPlayerLooper(player:queue,templateItem:AVPlayerItem(url:url))
 screen.player=queue;screen.videoGravity = .resizeAspectFill
 frame.addSublayer(screen)
 }
 func visible(_ yes:Bool){
 if loop==nil{return}
 if yes{queue.playImmediately(atRate:0.5)}else{queue.pause()}
 }
 func remove(){
 readiness?.invalidate();readiness=nil
 frame.removeFromSuperlayer();queue.pause();loop?.disableLooping();screen.player=nil;queue.removeAllItems()
 }
}

final class Showcase:NSView {
 var changed:(Int)->Void={_ in}
 func notify(_ id:Int){DispatchQueue.main.async{[weak self] in if self?.current?.number==id || self?.next?.number==id{self?.changed(id)}}}
 var current:Reel?,next:Reel?
 private(set) var held:Reel?
 // Keep one fully rendered layer during a manual switch, including rapid clicks.
 private func replace(with id:Int){
 let front=next?.announced==true ? next:current
 if held==nil,let front,front.screen.isReadyForDisplay{
 held=front;front.frame.opacity=1;front.visible(false)
 }
 for r in [current,next].compactMap({$0}) where r !== held{r.remove()}
 next=nil
 let incoming=add(id,held==nil ? 1:0)
 current=incoming
 guard held != nil else{return}
 incoming.readiness=incoming.screen.observe(\.isReadyForDisplay,options:[.initial,.new]){[weak self,weak incoming] _,_ in
 DispatchQueue.main.async{
 guard let incoming,incoming.screen.isReadyForDisplay else{return}
 self?.reveal(incoming)
 }
 }
 // A failed or stalled decoder must not pin the old scene indefinitely.
 DispatchQueue.main.asyncAfter(deadline:.now()+1){[weak self,weak incoming] in
 if let incoming{self?.reveal(incoming)}
 }
 }
 private func reveal(_ incoming:Reel){
 guard current===incoming,held != nil else{return}
 incoming.readiness=nil
 CATransaction.begin();CATransaction.setDisableActions(true)
 incoming.frame.opacity=1
 held?.remove();held=nil
 CATransaction.commit()
 }
 var active=playlist
 var choice = -1,auto=false
 var lastCue=0
 var timer:Timer?
 var seconds=0.0
 var previous=0.0
 var cycle=120.0,fade=30.0
 var shown=false
 /// The one in the window.
 private(set) static weak var shown:Showcase?
 override func viewDidMoveToWindow(){super.viewDidMoveToWindow();if window is ChassisWindow{Showcase.shown=self}}
 private var holding=false
 /// Stands still while the window changes its size.
 func hold(_ yes:Bool){holding=yes;for r in [current,next].compactMap({$0}){r.visible(!yes && shown)}}
 /// What it shows at the moment.
 func still()->CGImage?{
 guard let reel=(next?.frame.opacity ?? 0)>0.5 ? next:current else{return nil}
 reel.visible(false)
 if let frame=reel.screen.displayedPixelBuffer(){var image:CGImage?;VTCreateCGImageFromCVPixelBuffer(frame,options:nil,imageOut:&image);if let image{return image}}
 return (reel.frame.contents as? NSImage)?.cgImage(forProposedRect:nil,context:nil,hints:nil)
 }
 override init(frame:NSRect){super.init(frame:frame);wantsLayer=true;layer?.masksToBounds=true}
 required init?(coder:NSCoder){fatalError()}
 override func hitTest(_ point:NSPoint)->NSView?{nil}
 func select(_ index:Int,_ rotate:Bool,_ excluded:Int=0,cue:Int=0){
 let requested=cue != lastCue
 lastCue=cue
 let allowed=rotation(excluded)
 let list=rotate && !allowed.isEmpty ? allowed:playlist
 guard requested || index != choice || auto != rotate || active != list else{return}
 var start=validFilm(index)
 if !requested && rotate && auto,let old=current{
 start=next?.announced==true ? (next?.number ?? old.number):old.number
 if list.contains(old.number),next.map({list.contains($0.number)}) ?? true{
 active=list;choice=index
 return
 }
 }
 active=list
 if !requested && !list.contains(start){start=list.first(where:{$0>start}) ?? list.first ?? start}
 choice=index;auto=rotate;seconds=0
 if rotate,let old=current,old.number==start{
 next?.remove();next=nil
 if timer != nil{notify(start);return}
 }
 if next?.number==start{
 current?.remove();current=next;next=nil;current?.frame.opacity=1
 }
 if !rotate,current?.number==start{
 timer?.invalidate();timer=nil;next?.remove();next=nil;current?.visible(false);return
 }
 if current?.number != start{
 replace(with:start)
 }
 timer?.invalidate();timer=nil
 previous=CACurrentMediaTime()
 notify(start)
 guard rotate,!playlist.isEmpty else{return}
 shown=true;current?.visible(true)
 let t=Timer(timeInterval:0.1,repeats:true){[weak self] _ in self?.tick()}
 RunLoop.main.add(t,forMode:.common);timer=t
 }
 func add(_ id:Int,_ alpha:Float)->Reel{
 let r=Reel(id)
 CATransaction.begin();CATransaction.setDisableActions(true)
 r.frame.opacity=alpha;r.frame.frame=bounds;r.screen.frame=bounds
 layer?.addSublayer(r.frame)
 CATransaction.commit()
 return r
 }
 override func layout(){
 super.layout()
 CATransaction.begin();CATransaction.setDisableActions(true)
 for r in [current,next,held].compactMap({$0}){r.frame.frame=bounds;r.screen.frame=bounds}
 CATransaction.commit()
 }
 func tick(){
 let now=CACurrentMediaTime(),dt=now-previous;previous=now
 let visible=window?.occlusionState.contains(.visible) ?? false
 if holding{return}
 if visible != shown{shown=visible;current?.visible(shown);next?.visible(shown)}
 // A previously excluded cover plays once, then rejoin the selected rotation.
 guard held==nil,shown,auto,let old=current,let first=active.first,active.count>1 || first != old.number else{return}
 seconds+=min(0.25,dt)
 if seconds>=cycle-fade-1 && next==nil{
 let following=active.first(where:{$0>old.number}) ?? first
 next=add(following,0);next?.visible(true)
 }
 if let incoming=next,seconds>=cycle-fade{
 let a=min(1,max(0,(seconds-cycle+fade)/fade))
 CATransaction.begin();CATransaction.setDisableActions(true)
 incoming.frame.opacity=Float(a*a*(3-2*a));CATransaction.commit()
 if a>=0.5,!incoming.announced{incoming.announced=true;notify(incoming.number)}
 if a>=1{old.remove();current=incoming;next=nil;seconds=0}
 }
 }
 func shutdown(){
 timer?.invalidate();timer=nil
 held?.remove();held=nil
 current?.remove();next?.remove();current=nil;next=nil
 }
}
