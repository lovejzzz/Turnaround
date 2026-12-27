import SwiftUI

struct Release{let version,date:String,notes:[String]}
/// What each version brought, newest first. build.sh stops when the version it builds is missing here.
let releases:[Release]=[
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
 init(){
  super.init(frame:.zero)
  title="";isBordered=false;focusRingType = .exterior;setButtonType(.momentaryChange)
  toolTip="About Turnaround";setAccessibilityLabel("About Turnaround")
  target=self;action=#selector(show)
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
 }
 @objc func show(){
  if let about{about.close();return}
  guard let window,window.attachedSheet==nil,(window as? ChassisWindow)?.flight?.busy != true else{return}
  let host=NSHostingController(rootView:About())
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
 private func done(){if let escape{NSEvent.removeMonitor(escape)};escape=nil;about=nil}
 /// Before full screen: it would stay behind in the air.
 func dismiss(){about?.animates=false;about?.close()}
 func popoverWillClose(_ notification:Notification){closing=NSApp.currentEvent?.timestamp ?? -1;done()}
}
struct About:View{
 @AppStorage("caseHardware") private var skin=3
 @State private var history=false
 @State private var grown=false
 @Environment(\.accessibilityReduceMotion) private var still
 private var version:String{Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""}
 private var ivory:Color{CaseStyle(skin).text}
 var body:some View{
  Group{if history{changes}else{front}}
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
   Button{history=true}label:{
    HStack(spacing:8){
     Text("Version "+version).font(.system(size:13,weight:.semibold)).monospacedDigit()
     Spacer()
     Text("What’s new").font(.system(size:12)).foregroundStyle(ivory.opacity(0.62))
     Image(systemName:"chevron.right").font(.system(size:10,weight:.bold)).foregroundStyle(ivory.opacity(0.62))
    }.foregroundStyle(ivory).padding(.horizontal,13).frame(height:38).glassPanel().contentShape(Rectangle())
   }.buttonStyle(.plain).help("See what changed in each version").accessibilityLabel("Version "+version+", what’s new")
   UpdateRow(ivory:ivory)
   Text("Made by Tian Xing").font(.system(size:13,weight:.semibold)).engraved().padding(.vertical,2)
  }.onAppear{grown=true}
 }
 private var changes:some View{
  VStack(alignment:.leading,spacing:10){
   Button{history=false}label:{
    HStack(spacing:7){Image(systemName:"chevron.left").font(.system(size:11,weight:.bold));Text("What’s New").font(.system(size:16,weight:.bold))}.engraved().contentShape(Rectangle())
   }.buttonStyle(.plain).padding(.horizontal,3).help("Back").accessibilityLabel("Back")
   ScrollView{
    VStack(alignment:.leading,spacing:0){
     ForEach(releases,id:\.version){item in
      VStack(alignment:.leading,spacing:6){
       HStack(alignment:.firstTextBaseline){
        Text(item.version).font(.system(size:13,weight:.bold)).monospacedDigit().foregroundStyle(item.version==version ? Color(nsColor:WaveMark.middle):ivory)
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
