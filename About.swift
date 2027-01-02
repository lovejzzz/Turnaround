import SwiftUI
import Combine

struct Release{let version,date:String,notes:[String]}
/// What each version brought, newest first. build.sh stops when the version it builds is missing here.
let releases:[Release]=[
 Release(version:"1.77",date:"Jan 2, 2027",notes:[
  "Links to YouTube videos are looked up as soon as they are in the field too. Press Download a few seconds later and the file starts to come in at once.",
  "If what was looked up is no longer good by then, Turnaround starts over by itself."]),
 Release(version:"1.76",date:"Jan 2, 2027",notes:[
  "Songs from Spotify arrive in well under half the time. Turnaround no longer asks Spotify and YouTube for the same things again and again.",
  "It begins to look for a song as soon as its link is in the field. By the time you press Download, most of the waiting is over.",
  "Playlists from Spotify are read and downloaded faster too.",
  "MP3 files from Spotify links now have the best quality instead of 128 kbit/s, and OGG files are better as well. M4A and Opus are kept just as they come, without being encoded again.",
  "When several recordings fit a song equally well, the one most people listen to is taken, every time."]),
 Release(version:"1.75",date:"Dec 31, 2026",notes:[
  "The song now lies on one of twelve media, each in three looks: LP, 45, 78, tape reel, cassette, MiniDisc, CD, music box, 8-track, game cartridge, floppy disk and jukebox. Every style brings its own.",
  "In full screen, click the medium in the display and the banner turns into the place where you choose. The ones beside it stand on their edge and turn to the front when you click, swipe or press an arrow key.",
  "Volume, transpose and speed now each have a panel of their own, thirty-six in all. Every style has its own way to show them: meters that follow the music, a moon that fills, nixie tubes, an oscilloscope, tape reels, a strobe. Everything on them works, and new are a mute switch and a switch between shifted and original.",
  "Click any screw to change a panel: the library shows all twelve of its kind as modules you see from all sides, with their knobs, glass and circuit boards. The thirteenth is a blank plate that covers the place, for those who want less. Done or a click beside it keeps your choice, Cancel or Esc goes back. Turn on Use for All and the three change together.",
  "The knob at the top right opens the styles in the same place, in a walnut cabinet: the one you choose stands on the top shelf under its own light, the others below. In the small window it opens over the player.",
  "The media follow the song. The needle stands where the song is, tape winds from one reel to the other, and the 8-track lights the program it is on. Move to another place in the song and they go there too.",
  "The jukeboxes change the record when the song changes: the arm lifts, the old record goes back and the next one comes out with its own cover.",
  "Autoplay, beside the search field: when a song is over, the next one in its list follows. It is on from the start; a click turns it off. A loop, an edit and the last song of a list still end where they end.",
  "Smoother and lighter while a song plays: only what moves is drawn anew, which takes less than half the processor time. While its window is minimized or wholly covered, the app draws nothing and only plays. And a rare crash right after the start is gone.",
  "Every key and frame belongs to its style: Download, play and the answers in the windows are wine or teal Bakelite, silver, brass, china with a gold line, black lacquer or brushed titanium, with a lamp in the light of the style. Small keys stand up from their slots too, and all of them are lettered like the panels, in typefaces of the sixties.",
  "Black Kintsugi is cut from worn lacquer, with a few seams of old, rubbed gold. Each key broke in its own way."]),
 Release(version:"1.74",date:"Dec 28, 2026",notes:[
  "The menu of a right-click stays open, also with a trackpad.",
  "Click the name of a playlist to change it. A click anywhere else confirms the new name.",
  "A long line below the title goes by slowly while the song plays.",
  "Favorites goes away with the last star, and comes back with the next one.",
  "The keys of the playlists have the corners of the frame around them, and the star looks like the other signs."]),
 Release(version:"1.73",date:"Dec 28, 2026",notes:[
  "In full screen the playlists are one below the other, and the songs have more room."]),
 Release(version:"1.72",date:"Dec 28, 2026",notes:[
  "The library has playlists. Press + for a new one, drag songs in, drag the keys into any order. A Spotify playlist you download becomes one by itself, and the first star makes Favorites.",
  "Click the record: it changes to a 45, a 78, a tape reel, a cassette, a MiniDisc or a CD. Each style has its own.",
  "The waveform shows how loud the music is. Loud recordings are no longer one solid block.",
  "When a download fails, press Retry in the link field. Of many songs, only the missing ones are downloaded again.",
  "The lists of formats are made of the same material as the app, and FLAC comes first.",
  "The Paste button is gone: press ⌘V, also without clicking the field."]),
 Release(version:"1.71",date:"Dec 27, 2026",notes:[
  "The link field shows the download now: how far it is, and when it is done. Click it to enter the next link.",
  "When a download is done, a folder appears beside it: it shows the song in Finder. To open a file, drop it on the window or press ⌘O.",
  "Choose where downloads are saved: click the wave at the top, then Settings. Songs you already have stay in the library.",
  "Turnaround looks for a new version when it opens. You can switch this off in Settings.",
  "In full screen the waveform is higher, and the times and the cross under a loop are larger.",
  "The small window has more room for the library."]),
 Release(version:"1.70",date:"Dec 27, 2026",notes:[
  "In full screen every song in the library has a pair of scissors to edit it, and a waste basket to remove or delete it.",
  "Press B while you edit: the mouse becomes a blade and cuts wherever you click. B or Esc brings the arrow back. Marks have the key M there.",
  "While you edit, the grey parts are played too, as silence, so the playhead goes through the song just as you see it. The finished song goes on without them, or untick “Close gaps” when you press Done to keep them as silence.",
  "The [ and ] of a piece are easier to take hold of. The arrows in the grey are gone.",
  "The playhead turns into the blade in one smooth movement.",
  "In the small window, the menu you get with a right-click on a song has the look of the app."]),
 Release(version:"1.69",date:"Dec 26, 2026",notes:[
  "Edit a song in full screen: right-click it in the library, cut it at the playhead (S) and take pieces out (Delete). Marks work there too, and everything can be undone.",
  "What you cut away turns grey and stays where it is. Drag the [ or ] of a piece to change it, or the arrows to move the cut. Click a grey part and press Delete to close it up.",
  "Hold T and drag a piece to move it along the song without changing its length.",
  "Done asks where the edit goes: in Turnaround only, a new file beside the song, or the file itself. Videos too.",
  "Marks stand above the waveform now. Click one to write on it. Double-clicking a mark asks before it is deleted.",
  "Click one of the four screws of a panel to change the speed panel or the volume and transpose panel."]),
 Release(version:"1.68",date:"Dec 26, 2026",notes:[
  "Trim a song: right-click it in the library, drag the two edges and press Done. Trim it in Turnaround only, or trim the file.",
  "Audio Only from YouTube has a choice of format: Original, MP3, FLAC, M4A, Opus, OGG or WAV. Original keeps the sound as YouTube has it.",
  "The same choice is there when you download from a YouTube channel or playlist.",
  "In the small window the arrow on the Download button no longer runs into the lamp.",
  "A small fader for the volume takes the place of the loudspeaker in the small window."]),
 Release(version:"1.67",date:"Dec 25, 2026",notes:[
  "Every speed dial shows 25, 50, 75 and 100. Click a number and the dial turns there.",
  "In nine of the styles the disc went black at exactly 100%. It stays as it is now.",
  "A video sits at the right of its window, with the logo beside it.",
  "The bar under Download fills up from left to right, once per download.",
  "An update shows its progress in the same way, and a green check says that you are up to date.",
  "Glacier Tape: the volume and transpose panel is see-through too, like the speed panel."]),
 Release(version:"1.66",date:"Dec 25, 2026",notes:[
  "The left end of the waveform is always the very beginning of the song, also when you have zoomed in close to it.",
  "The speed and volume numbers can be dragged up and down, or left and right.",
  "The edges of a loop are easier to take hold of, and the pointer turns into a double arrow over them."]),
 Release(version:"1.65",date:"Dec 25, 2026",notes:[
  "With a loop, the space bar always starts at the beginning of the loop, unless you have put the playhead somewhere else.",
  "Swipe with two fingers to move along the waveform when it is zoomed in.",
  "Change the speed with , and . in steps of 5%, or with ⇧ in steps of 1%. You can also drag the number left or right.",
  "A click just before the waveform now puts the playhead at the very beginning.",
  "Check for Updates, in this window and in the menu, brings the newest Turnaround. The YouTube tools renew themselves.",
  "Title, artist and album of OGG and OPUS files are read.",
  "Turnaround comes as a disk image with everything it needs inside."]),
 Release(version:"1.62",date:"Dec 23, 2026",notes:[
  "A song you remove from the library leaves the player too. If it is playing, it stays until you pause it or it ends.",
  "The app no longer opens with a song you removed."]),
 Release(version:"1.61",date:"Dec 23, 2026",notes:[
  "The Video and Audio Only switch, and the one in the logo window, are now made of the same material as the case."]),
 Release(version:"1.60",date:"Dec 23, 2026",notes:[
  "Copper Groove is new: old roof copper with verdigris where water would have sat, and an ivory enamel speed knob."]),
 Release(version:"1.59",date:"Dec 23, 2026",notes:[
  "The speed panel, the volume and transpose panel and the case are now made of one and the same material in every style.",
  "Everything has some years on it now: rubbed edges, old wax, patina and fine scratches, different on every panel."]),
 Release(version:"1.58",date:"Dec 22, 2026",notes:[
  "A song you click in the library plays from the beginning. Its speed, loop, key and marks stay.",
  "In full screen, the new Mark button beside the zoom marks the place you hear with A, B, C…"]),
 Release(version:"1.57",date:"Dec 22, 2026",notes:[
  "Right-click a song in the library to remove it from the library or to delete its file.",
  "A removed song keeps its file. Open the file or download the song again to bring it back."]),
 Release(version:"1.56",date:"Dec 22, 2026",notes:[
  "The app has a new name: Turnaround. It was called Spotider.",
  "Your library is in the folder Turnaround Library now. Every song keeps its place, loop and marks.",
  "SLOW HD places the beginning of each note more exactly, above all grace notes over chords, and starts fewer notes that are not there.",
  "In SLOW HD, no more click when you pause or move to another place.",
  "The folder shown below the link is always the one of the song you hear."]),
 Release(version:"1.55",date:"Dec 22, 2026",notes:[
  "Click the wave at the top to see this window, with everything that changed."]),
 Release(version:"1.54",date:"Dec 22, 2026",notes:[
  "Going to full screen and back, the panels move and rearrange themselves.",
  "Videos play in the large panel, in step with the sound at any speed. The library shows a picture from the video.",
  "Paste a YouTube channel or a Spotify playlist and choose what to download."]),
 Release(version:"1.53",date:"Dec 21, 2026",notes:[
  "Open your own audio files: choose, paste or drop them, then add them to the library."]),
 Release(version:"1.52",date:"Dec 21, 2026",notes:[
  "SLOW HD is always on at 40% speed and below. There is no switch to think about."]),
 Release(version:"1.51",date:"Dec 21, 2026",notes:[
  "SLOW HD has its own lever beside the speed knob."]),
 Release(version:"1.50",date:"Dec 21, 2026",notes:[
  "The whole app is in English."]),
 Release(version:"1.49",date:"Dec 21, 2026",notes:[
  "Search the library with ⌘F.",
  "Every song remembers its position, speed, loop and transposition.",
  "The play keys on keyboards and headphones work.",
  "SLOW HD also works while transposing.",
  "A finished download no longer replaces the song you are practicing.",
  "Playback carries on when you change headphones or speakers.",
  "Starts faster, and uses less power when idle."]),
 Release(version:"1.48",date:"Dec 21, 2026",notes:[
  "SLOW HD sounds steadier: notes no longer swell and fade as much."]),
 Release(version:"1.47",date:"Dec 21, 2026",notes:[
  "SLOW HD: a new way of slowing music down, for clearer sound at 40% speed and below."]),
 Release(version:"1.42 – 1.46",date:"Dec 21, 2026",notes:[
  "Show only your favorites, and find a song’s file in Finder.",
  "Each style brings its own film for the banner.",
  "The macOS title bar no longer covers the controls in full screen."]),
 Release(version:"1.35 – 1.41",date:"Dec 21, 2026",notes:[
  "Styles for the whole case, with the knob at the top right.",
  "New speed dials and mixer panels.",
  "More films for the banner.",
  "The app has its own title bar."]),
 Release(version:"1.32 – 1.34",date:"Dec 20 – 21, 2026",notes:[
  "Drag the record to scratch.",
  "Mark places with B, and play again with R.",
  "Favorites."]),
 Release(version:"1.12 – 1.31",date:"Dec 20, 2026",notes:[
  "Transpose by semitones, and set the volume.",
  "Drop audio files on the window.",
  "Loop from the pin with L, and drag the edges of the loop.",
  "Downloads show their progress on a tape."]),
 Release(version:"1.6 – 1.11",date:"Dec 20, 2026",notes:[
  "Play from 10% to 200% speed, and loop a passage.",
  "A library of your downloads.",
  "Full screen for practicing, with a waveform you can zoom."]),
 Release(version:"1.0 – 1.5",date:"Dec 20, 2026",notes:[
  "Download from Spotify and YouTube, as audio or video.",
  "Logos and banner pictures to choose from."])
]

enum WaveMark{
 static let bars:[CGFloat]=[4,8,12,16,12,8,4]
 static let middle=NSColor(srgbRed:1,green:0.46,blue:0.29,alpha:1),side=NSColor(srgbRed:0.773,green:0.678,blue:0.58,alpha:1)
}
/// The wave in the title bar. A click opens About; dragging it moves the window, like the rest of the bar.
final class WaveKey:NSButton,NSPopoverDelegate{
 private var hovered=false{didSet{needsDisplay=true}}
 private var area:NSTrackingArea?
 private var about:NSPopover?
 var open:Bool{about != nil}
 /// The click that closed the window must not open it again.
 private var closing:TimeInterval = -1
 private var pressed:NSEvent?
 private var escape:Any?
 private var news=false{didSet{if news != oldValue{needsDisplay=true;toolTip=news ? "A new version is here":"About Turnaround";setAccessibilityLabel(toolTip!)}}}
 private var listening:AnyCancellable?
 init(){
  super.init(frame:.zero)
  title="";isBordered=false;focusRingType = .exterior;setButtonType(.momentaryChange)
  toolTip="About Turnaround";setAccessibilityLabel("About Turnaround")
  target=self;action=#selector(show)
  listening=MainActor.assumeIsolated{Update.shared.$state.sink{[weak self] s in if case .found=s{self?.news=true}else{self?.news=false}}}
 }
 required init?(coder:NSCoder){fatalError()}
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
 override func mouseDown(with event:NSEvent){
  if event.timestamp==closing{return}
  pressed=event;isHighlighted=true
 }
 override func mouseDragged(with event:NSEvent){
  guard let first=pressed,hypot(event.locationInWindow.x-first.locationInWindow.x,event.locationInWindow.y-first.locationInWindow.y)>3 else{return}
  pressed=nil;isHighlighted=false;window?.performDrag(with:first)
 }
 override func mouseUp(with event:NSEvent){
  guard pressed != nil else{return}
  pressed=nil;isHighlighted=false
  if bounds.contains(convert(event.locationInWindow,from:nil)){show()}
 }
 override func draw(_ dirtyRect:NSRect){
  for (i,h) in WaveMark.bars.enumerated(){
   let color=i==3 ? WaveMark.middle:WaveMark.side
   (isHighlighted ? color.blended(withFraction:0.3,of:.black)!:hovered ? color.blended(withFraction:0.45,of:.white)!:color).setFill()
   NSBezierPath(roundedRect:NSRect(x:bounds.midX+CGFloat(i-3)*5-1,y:bounds.midY-h/2,width:2,height:h),xRadius:1,yRadius:1).fill()
  }
  if news{ // a lamp beside the wave: a new version waits
   let lamp=NSRect(x:bounds.midX+19,y:isFlipped ? bounds.midY-9:bounds.midY+4,width:5,height:5)
   WaveMark.middle.setFill();NSBezierPath(ovalIn:lamp).fill()
  }
 }
 @objc func show(){if let about{about.close()}else{present(.front)}}
 func present(_ page:About.Page){
  guard about==nil,let window,window.attachedSheet==nil,(window as? ChassisWindow)?.flight?.busy != true else{return}
  let host=NSHostingController(rootView:About(page:page){[weak self] in self?.chooseFolder()})
  host.sizingOptions=[.preferredContentSize]
  let item=NSPopover();item.behavior = .transient;item.appearance=NSAppearance(named:.darkAqua);item.contentViewController=host;item.delegate=self
  item.show(relativeTo:bounds.insetBy(dx:0,dy:4),of:self,preferredEdge:.maxY);about=item
  escape=NSEvent.addLocalMonitorForEvents(matching:.keyDown){[weak self] event in // the keyboard stays with the player
   guard event.keyCode==53,let about=self?.about else{return event}
   about.close();return nil
  }
  if let frame=host.view.superview{ // the arrow in the color of the window
   let back=NSBox(frame:frame.bounds);back.boxType = .custom;back.borderWidth=0;back.fillColor=NSColor(srgbRed:25/255,green:23/255,blue:21/255,alpha:1)
   back.autoresizingMask=[.width,.height];frame.addSubview(back,positioned:.below,relativeTo:host.view)
  }
 }
 /// The window for choosing hangs from the main window; afterwards the settings are there again.
 private func chooseFolder(){
  guard let window else{return}
  dismiss()
  let panel=NSOpenPanel()
  panel.canChooseFiles=false;panel.canChooseDirectories=true;panel.canCreateDirectories=true;panel.allowsMultipleSelection=false
  panel.directoryURL=fm.fileExists(atPath:folder.path) ? folder:homeFolder.deletingLastPathComponent()
  panel.message="Choose where downloads are saved";panel.prompt="Choose"
  panel.beginSheetModal(for:window){[weak self] answer in
   var problem=""
   if answer == .OK,let url=panel.url{do{try Places.choose(url)}catch{problem=error.localizedDescription}}
   DispatchQueue.main.asyncAfter(deadline:.now()+0.35){self?.present(.settings(problem))} // when the sheet is gone
  }
 }
 private func done(){if let escape{NSEvent.removeMonitor(escape)};escape=nil;about=nil}
 /// Before full screen: it would stay behind in the air.
 func dismiss(){about?.animates=false;about?.close()}
 func popoverWillClose(_ notification:Notification){closing=NSApp.currentEvent?.timestamp ?? -1;done()}
}
struct About:View{
 @AppStorage("caseHardware") private var skin=3
 enum Page:Equatable{case front,history,settings(String);static let setup=Page.settings("")}
 @State var page=Page.front
 var change:()->Void={}
 @AppStorage(Places.key) private var downloads=""
 @State private var grown=false
 @State private var pointed=false
 @AppStorage(Update.quietly) private var quietly=true
 @Environment(\.accessibilityReduceMotion) private var still
 private var version:String{Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""}
 private var ivory:Color{CaseStyle(skin).text}
 var body:some View{
  Group{switch page{case .front:front;case .history:changes;case .settings(let problem):settings(problem)}}
  .padding(14).frame(width:340)
  .background(Plate(bottom:6)).padding(8).background(Color(hex:0x191715))
  .environment(\.caseID,CaseStyle(skin).id).environment(\.colorScheme,.dark)
 }
 private var front:some View{
  VStack(spacing:12){
   VStack(spacing:14){
    HStack(spacing:9){
     ForEach(0..<7,id:\.self){i in
      Capsule().fill(Color(nsColor:i==3 ? WaveMark.middle:WaveMark.side)).frame(width:6,height:grown || still ? WaveMark.bars[i]*3.5:6)
      .animation(still ? nil:.spring(response:0.5,dampingFraction:0.55).delay(0.06*Double(abs(i-3))+0.08),value:grown)
     }
    }.frame(height:58).accessibilityHidden(true)
    Text("TURNAROUND").font(.system(size:30,weight:.black)).tracking(-1.3).foregroundStyle(Color(hex:0xffeedb))
   }.frame(maxWidth:.infinity).frame(height:154).glassPanel()
   Button{page = .setup}label:{
    HStack(spacing:8){
     Word("Settings",cap:8.6)
     Spacer()
     Image(systemName:"chevron.right").font(.system(size:10,weight:.bold)).foregroundStyle(ivory.opacity(0.62))
    }.foregroundStyle(ivory).padding(.horizontal,13).frame(height:38).background(LowFace().padding(2.5)).glassPanel().contentShape(Rectangle())
   }.buttonStyle(.plain).help("Choose where downloads are saved")
   UpdateRow(ivory:ivory)
   VStack(spacing:1){
    Button{page = .history}label:{
     Text("Version "+version).font(.system(size:12,weight:.semibold)).monospacedDigit().underline(pointed).engraved().opacity(pointed ? 1:0.82).padding(.horizontal,12).padding(.vertical,4).contentShape(Rectangle())
    }.buttonStyle(.plain).onHover{pointed=$0}.onDisappear{pointed=false}.help("What’s new").accessibilityLabel("Version "+version+", what’s new")
    Text("Made by Tian Xing").font(.system(size:13,weight:.semibold)).engraved().padding(.bottom,2)
   }
  }.onAppear{grown=true}
 }
 private func back(_ title:String)->some View{
  Button{page = .front}label:{
   HStack(spacing:7){Image(systemName:"chevron.left").font(.system(size:11,weight:.bold));Text(title).font(.system(size:16,weight:.bold))}.engraved().contentShape(Rectangle())
  }.buttonStyle(.plain).padding(.horizontal,3).help("Back").accessibilityLabel("Back")
 }
 private func key(_ title:String,_ act:@escaping()->Void)->some View{
  Button(action:act){Word(title,cap:8.6).foregroundStyle(ivory).frame(maxWidth:.infinity).frame(height:37).background(LowFace().padding(2.5)).glassPanel().contentShape(Rectangle())}.buttonStyle(.plain)
 }
 private func settings(_ problem:String)->some View{
  VStack(alignment:.leading,spacing:10){
   back("Settings")
   Button(action:Places.show){
    VStack(alignment:.leading,spacing:6){
     Text("Download Folder").font(.system(size:13,weight:.semibold))
     HStack(alignment:.firstTextBaseline,spacing:8){
      Image(systemName:"folder").font(.system(size:12))
      Text(((downloads.isEmpty ? homeFolder.path:downloads) as NSString).abbreviatingWithTildeInPath).font(.system(size:12)).lineLimit(3).multilineTextAlignment(.leading).fixedSize(horizontal:false,vertical:true)
     }.foregroundStyle(ivory.opacity(0.75))
     if !problem.isEmpty{Text(problem).font(.system(size:12)).foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true)}
    }.foregroundStyle(ivory).padding(13).frame(maxWidth:.infinity,alignment:.leading).glassPanel().contentShape(Rectangle())
   }.buttonStyle(.plain).help("Show this folder in Finder")
   HStack(spacing:10){
    if !downloads.isEmpty{key("Use Default"){page = .setup;Places.reset()}.help("Back to "+(homeFolder.path as NSString).abbreviatingWithTildeInPath)}
    key("Change…",change)
   }
   Text("New downloads go here. Songs you already have stay where they are, and stay in the library.").font(.system(size:12,weight:.medium)).engraved().fixedSize(horizontal:false,vertical:true).padding(.horizontal,3)
   Button{quietly.toggle()}label:{
    HStack(spacing:10){
     Tick(mark:quietly ? .on:.off,side:17)
     Text("Check for updates when Turnaround opens").font(.system(size:13,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.85)
     Spacer(minLength:0)
    }.foregroundStyle(ivory).padding(.horizontal,13).frame(height:38).glassPanel().contentShape(Rectangle())
   }.buttonStyle(.plain).accessibilityLabel("Check for updates when Turnaround opens").accessibilityValue(quietly ? "On":"Off").accessibilityAddTraits(.isToggle)
  }
 }
 private var changes:some View{
  VStack(alignment:.leading,spacing:10){
   back("What’s New")
   ScrollView{
    VStack(alignment:.leading,spacing:0){
     ForEach(releases,id:\.version){item in
      VStack(alignment:.leading,spacing:6){
       HStack(alignment:.firstTextBaseline){
        Text(item.version).font(.system(size:13,weight:.bold)).monospacedDigit().foregroundStyle(item.version==version ? CaseStyle(skin).glow:ivory)
        Spacer()
        Text(item.date).font(.system(size:11)).foregroundStyle(ivory.opacity(0.6))
       }.accessibilityElement(children:.combine).accessibilityAddTraits(.isHeader)
       ForEach(item.notes,id:\.self){note in
        HStack(alignment:.firstTextBaseline,spacing:7){
         Text("•").foregroundStyle(ivory.opacity(0.5)).accessibilityHidden(true)
         Text(note).fixedSize(horizontal:false,vertical:true)
        }.font(.system(size:12)).foregroundStyle(ivory.opacity(0.88))
       }
      }.padding(.horizontal,13).padding(.vertical,11).frame(maxWidth:.infinity,alignment:.leading)
      .overlay(alignment:.bottom){Rectangle().fill(.white.opacity(0.07)).frame(height:1)}
     }
    }
   }.frame(height:372).clipShape(RoundedRectangle(cornerRadius:4)).glassPanel()
  }
 }
}
