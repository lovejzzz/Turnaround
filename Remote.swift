import AppKit
import Combine
import MediaPlayer
/// The play key of the keyboard and of headphones, and the player in Control Center.
final class Remote{
 private let p:Player
 private var watching=[AnyCancellable]()
 private var said=(at:0.0,rate:0.0,when:0.0),begun=false
 init(_ player:Player){
 p=player
 let c=MPRemoteCommandCenter.shared()
 on(c.togglePlayPauseCommand){p,_ in p.toggle()}
 on(c.playCommand){p,_ in if !p.isPlaying{p.toggle()}}
 on(c.pauseCommand){p,_ in if p.isPlaying{p.toggle()}}
 on(c.changePlaybackPositionCommand){p,e in if let e=e as? MPChangePlaybackPositionCommandEvent{p.seek(e.positionTime)}}
 Publishers.MergeMany(p.$isPlaying.map{_ in ()}.eraseToAnyPublisher(),p.$duration.map{_ in ()}.eraseToAnyPublisher(),p.$image.map{_ in ()}.eraseToAnyPublisher(),p.$speed.map{_ in ()}.eraseToAnyPublisher(),p.$studio.map{_ in ()}.eraseToAnyPublisher())
 .debounce(for:.milliseconds(60),scheduler:RunLoop.main).sink{[weak self] in self?.tell()}.store(in:&watching)
 // Control Center counts on by itself; it only needs to hear of jumps
 p.head.moved.sink{[weak self] t in guard let self,self.begun,!self.p.holding,abs(t-self.said.at-self.said.rate*(ProcessInfo.processInfo.systemUptime-self.said.when))>0.7 else{return};self.tell(t)}.store(in:&watching)
 }
 private func on(_ command:MPRemoteCommand,_ act:@escaping(Player,MPRemoteCommandEvent)->Void){
 command.addTarget{[weak p] event in
 guard let p,p.duration>0 else{return .noActionableNowPlayingItem}
 if Thread.isMainThread{act(p,event)}else{DispatchQueue.main.async{act(p,event)}}
 return .success
 }
 }
 private func tell(_ at:Double?=nil){
 if p.isPlaying{begun=true} // until something was played here, the key belongs to whoever had it
 guard begun else{return}
 guard p.file != nil else{MPNowPlayingInfoCenter.default().nowPlayingInfo=nil;MPNowPlayingInfoCenter.default().playbackState = .stopped;return}
 let center=MPNowPlayingInfoCenter.default(),rate=p.isPlaying ? (p.studio ? Double(p.speed)/100:1):0
 said=(at ?? p.at,rate,ProcessInfo.processInfo.systemUptime)
 var info:[String:Any]=[MPMediaItemPropertyTitle:p.title,MPMediaItemPropertyArtist:p.artist,MPMediaItemPropertyPlaybackDuration:p.duration,
 MPNowPlayingInfoPropertyElapsedPlaybackTime:said.at,MPNowPlayingInfoPropertyPlaybackRate:rate,MPNowPlayingInfoPropertyMediaType:MPNowPlayingInfoMediaType.audio.rawValue]
 if let image=p.image{info[MPMediaItemPropertyArtwork]=MPMediaItemArtwork(boundsSize:image.size){_ in image}}
 center.nowPlayingInfo=info;center.playbackState=p.isPlaying ? .playing:.paused
 }
}
