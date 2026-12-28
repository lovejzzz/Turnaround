import SwiftUI

/// A question or a message, made of the same material as the window it hangs from.
struct Ask:Identifiable{
 struct Answer:Identifiable{
  enum Kind{case main,plain,grave}
  let title:String
  var kind=Kind.plain,help=""
  var act:()->Void={}
  var id:String{title}
 }
 let id=UUID()
 let title:String,note:String
 let answers:[Answer],cancel:Bool
 /// Something to choose along with the answer; the words under it say what that means.
 struct Check{let title:String,on:String,off:String,value:Binding<Bool>}
 var check:Check?=nil
}
private struct AskCheck:View{
 let check:Ask.Check
 @State private var on:Bool
 @Environment(\.caseID) private var skin
 @Environment(\.accessibilityReduceMotion) private var reduced
 init(_ check:Ask.Check){self.check=check;_on=State(initialValue:check.value.wrappedValue)}
 var body:some View{
  Button{on.toggle();check.value.wrappedValue=on}label:{
   HStack(spacing:10){
    Image(systemName:"checkmark").font(.system(size:11,weight:.heavy)).foregroundStyle(CaseStyle(skin).glow).opacity(on ? 1:0)
     .frame(width:20,height:20).glassPanel()
    VStack(alignment:.leading,spacing:1){
     Text(check.title).font(.system(size:13,weight:.bold))
     ZStack(alignment:.leading){ // both, so that nothing moves
      Text(check.on).opacity(on ? 1:0);Text(check.off).opacity(on ? 0:1)
     }.font(.system(size:11,weight:.medium)).lineLimit(1)
    }.engraved()
    Spacer(minLength:0)
   }.contentShape(Rectangle()).animation(reduced ? nil:.easeInOut(duration:0.14),value:on)
  }.buttonStyle(.plain).padding(.horizontal,4).padding(.top,1).padding(.bottom,2)
  .accessibilityElement(children:.ignore).accessibilityLabel(check.title).accessibilityValue(on ? "On, "+check.on:"Off, "+check.off).accessibilityAddTraits(.isToggle).accessibilityAction{on.toggle();check.value.wrappedValue=on}
 }
}
private struct AskKey:ButtonStyle{
 var ink:Color
 @Environment(\.accessibilityReduceMotion) private var reduced
 func makeBody(configuration:Configuration)->some View{
  let down=configuration.isPressed
  return configuration.label.font(.system(size:14,weight:.semibold)).lineLimit(1).foregroundStyle(ink).frame(maxWidth:.infinity).frame(height:38)
  .glassPanel().overlay(RoundedRectangle(cornerRadius:4).fill(.white.opacity(down ? 0.1:0)).allowsHitTesting(false))
  .offset(y:down ? 0.8:0).contentShape(Rectangle()).animation(reduced ? nil:.easeOut(duration:0.08),value:down)
 }
}
private struct AskSheet:View{
 let ask:Ask,close:()->Void
 @Environment(\.caseID) private var skin
 @ViewBuilder private func key(_ a:Ask.Answer)->some View{
  let button=Button{close();a.act()}label:{Text(a.title)}.help(a.help)
  switch a.kind{
  case .main:button.buttonStyle(GraphiteDownload(hovered:false,ready:true,running:false)).keyboardShortcut(.defaultAction)
  case .plain:button.buttonStyle(AskKey(ink:CaseStyle(skin).text))
  case .grave:button.buttonStyle(AskKey(ink:Color(hex:0xff7a66)))
  }
 }
 private var cancel:some View{Button("Cancel",action:close).buttonStyle(AskKey(ink:CaseStyle(skin).text)).keyboardShortcut(.cancelAction)}
 var body:some View{
  VStack(spacing:14){
   VStack(spacing:5){
    Text(ask.title).font(.system(size:16,weight:.bold)).lineLimit(3).accessibilityAddTraits(.isHeader)
    if !ask.note.isEmpty{Text(ask.note).font(.system(size:12,weight:.medium)).lineLimit(8)}
   }.engraved().multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true).padding(.horizontal,6).padding(.top,4)
   if ask.answers.count==1,ask.cancel{HStack(spacing:10){cancel;key(ask.answers[0])}}
   else{VStack(spacing:9){ForEach(ask.answers){key($0)};if ask.cancel{cancel}}}
   if let check=ask.check{AskCheck(check)}
  }
  .padding(16).frame(width:300).background(Plate(bottom:6)).padding(8).background(Color(hex:0x191715))
  .environment(\.colorScheme,.dark)
 }
}
private struct Asking:ViewModifier{
 @Binding var shown:Bool
 let make:()->Ask
 @State private var ask:Ask? // as it was when it was asked, also while it goes away
 @Environment(\.caseID) private var skin
 func body(content:Content)->some View{
  content.background{
   Color.clear.sheet(item:Binding(get:{ask},set:{ask=$0;if $0==nil{shown=false}})){now in
    AskSheet(ask:now){ask=nil;shown=false}.environment(\.caseID,skin)
   }
  }
  .onChange(of:shown,initial:true){if shown{if ask==nil{ask=make()}}else{ask=nil}}
 }
}
extension View{
 func ask(_ shown:Binding<Bool>,_ title:String,note:String="",cancel:Bool=true,_ answers:[Ask.Answer],check:Ask.Check?=nil)->some View{
  modifier(Asking(shown:shown){Ask(title:title,note:note,answers:answers,cancel:cancel,check:check)})
 }
 func tell(_ shown:Binding<Bool>,_ title:String,note:String="")->some View{ask(shown,title,note:note,cancel:false,[.init(title:"OK",kind:.main)])}
}

// MARK: the choices at the mouse, after a right-click

struct Deed:Identifiable{
 let title:String,icon:String
 var grave=false,apart=false // apart: a line above it
 var on:Bool?=nil // one of several settings: the one that is on has a tick
 let act:()->Void
 var id:String{title}
}
private final class Pick:ObservableObject{@Published var at:Int?}
private struct ChoiceList:View{
 let all:[Deed],width:CGFloat,take:(Deed)->Void
 @ObservedObject var pick:Pick
 @Environment(\.caseID) private var skin
 var body:some View{
  let style=CaseStyle(skin)
  VStack(spacing:2){
   ForEach(all.indices,id:\.self){i in
    let c=all[i],on=pick.at==i,ink=c.grave ? Color(hex:0xff7a66):style.text
    if c.apart{Rectangle().fill(style.text.opacity(0.16)).frame(height:1).padding(.horizontal,6).padding(.vertical,2)}
    Button{take(c)}label:{
     HStack(spacing:9){
      Image(systemName:c.on==nil ? c.icon:"checkmark").font(.system(size:12,weight:.semibold)).frame(width:18).opacity(c.on==false ? 0:1)
      Text(c.title).font(.system(size:13,weight:.semibold)).lineLimit(1)
      Spacer(minLength:14)
     }.foregroundStyle(ink).padding(.horizontal,8).frame(height:32)
     .background(ink.opacity(on ? 0.17:0),in:RoundedRectangle(cornerRadius:3)).contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityAddTraits(c.on==true ? .isSelected:[]).onHover{if $0{pick.at=i}else if pick.at==i{pick.at=nil}}
   }
  }.padding(4).frame(minWidth:width).glassPanel().padding(9).fixedSize().background(Plate(bottom:6)).padding(10)
  .environment(\.colorScheme,.dark)
 }
}
/// A small window of its own, so that it can reach over the edge of the app's.
final class ChoicePanel:NSPanel{
 private(set) static var open:ChoicePanel?
 private var monitor:Any?,gone=[NSObjectProtocol](),done:()->Void={}
 private let pick=Pick()
 override var canBecomeKey:Bool{true}
 static func show(_ all:[Deed],at point:NSPoint,under key:NSRect?=nil,over window:NSWindow,skin:Int,done:@escaping()->Void){
  open?.shut()
  let p=ChoicePanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
  p.isOpaque=false;p.backgroundColor = .clear;p.hasShadow=false;p.isReleasedWhenClosed=false;p.done=done
  p.collectionBehavior=[.fullScreenAuxiliary,.transient]
  let take={[weak p,weak window](c:Deed) in p?.shut();window?.makeKeyAndOrderFront(nil);c.act()}
  let host=NSHostingView(rootView:ChoiceList(all:all,width:key?.width ?? 0,take:take,pick:p.pick).environment(\.caseID,skin))
  p.contentView=host;let size=host.fittingSize
  // its corner is at the mouse, unless the screen ends there
  let room=(window.screen ?? NSScreen.main)?.visibleFrame ?? window.frame
  var x=min(point.x-10,room.maxX-size.width),y=max(point.y+10-size.height,room.minY)
  if let key{ // a list that hangs from a key: the glass is right below it, or above when there is no room
   x=min(key.minX-19,room.maxX-size.width);y=key.minY+5-size.height
   if y<room.minY{y=key.maxY-5}
   p.pick.at=all.firstIndex{$0.on==true}
  }
  p.setFrame(NSRect(x:max(room.minX,x),y:y,width:size.width,height:size.height),display:true)
  window.addChildWindow(p,ordered:.above);open=p;p.makeKeyAndOrderFront(nil)
  p.monitor=NSEvent.addLocalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown,.otherMouseDown,.scrollWheel,.keyDown]){[weak p] e in
   guard let p else{return e}
   if e.type != .keyDown{
    if e.window===p{return e}
    // two fingers that press a trackpad, or a finger on a mouse, scroll a hair as well: that is no wish to close it
    if e.type == .scrollWheel{return e.phase.isDisjoint(with:[.ended,.cancelled]) && e.momentumPhase.isDisjoint(with:[.ended,.cancelled]) ? nil:e}
    p.shut();return e.type == .leftMouseDown ? nil:e // a click beside it only closes it
   }
   switch e.keyCode{
   case 125:p.pick.at=p.pick.at.map{($0+1)%all.count} ?? 0
   case 126:p.pick.at=p.pick.at.map{($0+all.count-1)%all.count} ?? all.count-1
   case 36,76,49:if let i=p.pick.at{take(all[i])}
   case 53:p.shut()
   default:if !e.modifierFlags.intersection([.command,.control]).isEmpty{p.shut();return e}
   }
   return nil
  }
  // It goes when one turns to another app or window. That the window below it is the key one again does not matter.
  p.gone=[NotificationCenter.default.addObserver(forName:NSWindow.didResignKeyNotification,object:p,queue:.main){[weak p] _ in
   DispatchQueue.main.async{guard let p,!p.isKeyWindow else{return};if !NSApp.isActive || NSApp.keyWindow != nil && NSApp.keyWindow !== p.parent{p.shut()}}
  },NotificationCenter.default.addObserver(forName:NSApplication.didResignActiveNotification,object:nil,queue:.main){[weak p] _ in p?.shut()}]
 }
 func shut(){
  guard Self.open===self else{return}
  Self.open=nil
  if let monitor{NSEvent.removeMonitor(monitor)};gone.forEach(NotificationCenter.default.removeObserver)
  let back=parent;back?.removeChildWindow(self);orderOut(nil);if NSApp.isActive{back?.makeKey()}
  done()
 }
}
/// A key that shows the setting and opens the list of all of them.
struct DropKey:View{
 let name:String,text:String
 let choices:[(String,Bool,()->Void)]
 var width:CGFloat=100,height:CGFloat=36
 @State private var open=false
 @State private var place=Place()
 @Environment(\.caseID) private var skin
 final class Place{weak var view:NSView?}
 private struct Mark:NSViewRepresentable{
  let place:Place
  func makeNSView(context:Context)->NSView{let v=NSView();place.view=v;return v}
  func updateNSView(_ v:NSView,context:Context){place.view=v}
 }
 private func show(){
  guard let v=place.view,let window=v.window else{return}
  let key=window.convertToScreen(v.convert(v.bounds,to:nil))
  open=true
  ChoicePanel.show(choices.map{c in Deed(title:c.0,icon:"",on:c.1,act:c.2)},at:key.origin,under:key,over:window,skin:skin){open=false}
 }
 var body:some View{
  Button(action:show){
   HStack(spacing:4){
    Text(text).tracking(text==text.uppercased() ? 1:0).lineLimit(1);Spacer(minLength:0)
    Image(systemName:"chevron.down").font(.system(size:10,weight:.bold)).rotationEffect(.degrees(open ? 180:0))
   }.foregroundStyle(CaseStyle(skin).text).padding(.horizontal,11).frame(width:width,height:height)
   .background(CaseStyle(skin).text.opacity(open ? 0.1:0)).contentShape(Rectangle())
  }.buttonStyle(.plain).glassPanel().background(Mark(place:place))
  .accessibilityElement(children:.ignore).accessibilityLabel(name).accessibilityValue(text).accessibilityAddTraits(.isButton).accessibilityAction(.default,show)
 }
}
/// Takes only right-clicks (and clicks with ⌃); everything else goes to what is below.
private struct RightClick:NSViewRepresentable{
 let act:(NSPoint,NSWindow)->Void
 final class Area:NSView{
  var act:(NSPoint,NSWindow)->Void={_,_ in}
  override func hitTest(_ point:NSPoint)->NSView?{
   guard let e=NSApp.currentEvent,e.type == .rightMouseDown || e.type == .leftMouseDown && e.modifierFlags.contains(.control) else{return nil}
   return super.hitTest(point)
  }
  override func acceptsFirstMouse(for event:NSEvent?)->Bool{true}
  private func ask(_ e:NSEvent){if let window{act(window.convertPoint(toScreen:e.locationInWindow),window)}}
  override func rightMouseDown(with e:NSEvent){ask(e)}
  override func mouseDown(with e:NSEvent){ask(e)}
 }
 func makeNSView(context:Context)->Area{let v=Area();v.act=act;return v}
 func updateNSView(_ v:Area,context:Context){v.act=act}
}
private struct Choices:ViewModifier{
 let all:[Deed]
 @State private var open=false
 @Environment(\.caseID) private var skin
 func body(content:Content)->some View{
  content.background(RoundedRectangle(cornerRadius:4).fill(CaseStyle(skin).text.opacity(open ? 0.1:0)))
  .overlay{if !all.isEmpty{RightClick{at,window in open=true;ChoicePanel.show(all,at:at,over:window,skin:skin){open=false}}.accessibilityHidden(true)}}
  .accessibilityActions{ForEach(all){c in Button(c.title,action:c.act)}}
 }
}
extension View{
 func choices(_ all:[Deed])->some View{modifier(Choices(all:all))}
}
