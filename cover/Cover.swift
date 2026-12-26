// Draws the background of the disk image's window: swift cover/Cover.swift <folder> writes cover.png and cover@2x.png;
// tiffutil -cathidpicheck cover.png cover@2x.png -out cover/cover.tiff puts them together
import SwiftUI
let W:CGFloat=720,H:CGFloat=500 // the window shows 460; the rest is there in case Finder makes it taller
func picture(_ p:String)->Image{Image(nsImage:NSImage(contentsOfFile:p)!)}
struct Screw:View{
 let turn:Double
 var body:some View{
 Circle().fill(.radialGradient(colors:[Color(white:0.86),Color(white:0.42)],center:.init(x:0.35,y:0.3),startRadius:0,endRadius:9)).frame(width:12,height:12)
 .overlay(Capsule().fill(.black.opacity(0.65)).frame(width:9,height:1.6).rotationEffect(.degrees(turn))).overlay(Circle().stroke(.black.opacity(0.6),lineWidth:0.8)).shadow(color:.black.opacity(0.5),radius:1,y:1)
 }
}
struct Well:View{ // where an icon stands
 var body:some View{
 RoundedRectangle(cornerRadius:20).fill(.white.opacity(0.07)).frame(width:196,height:184)
 .overlay(RoundedRectangle(cornerRadius:20).stroke(.linearGradient(colors:[.black.opacity(0.55),.white.opacity(0.35)],startPoint:.top,endPoint:.bottom),lineWidth:1.2))
 }
}
struct Arrow:Shape{
 func path(in r:CGRect)->Path{Path{p in
 let m=r.midY,h=r.height*0.17,n=r.maxX-r.height*0.62
 p.move(to:.init(x:r.minX,y:m-h));p.addLine(to:.init(x:n,y:m-h));p.addLine(to:.init(x:n,y:r.minY));p.addLine(to:.init(x:r.maxX,y:m));p.addLine(to:.init(x:n,y:r.maxY));p.addLine(to:.init(x:n,y:m+h));p.addLine(to:.init(x:r.minX,y:m+h));p.closeSubpath()
 }}
}
struct Cover:View{
 var body:some View{
 ZStack(alignment:.topLeading){
 picture("dials/Sheet3.jpg").resizable().scaledToFill().frame(width:W,height:H).clipped().overlay(Color(red:0.42,green:0.38,blue:0.34).blendMode(.multiply).opacity(0.30))
 .overlay(LinearGradient(colors:[.black.opacity(0.28),.clear,.clear],startPoint:.init(x:0.5,y:0.42),endPoint:.init(x:0.5,y:0.75)))
 picture("scenes/1.png").resizable().interpolation(.high).frame(width:W,height:W/3)
 VStack(alignment:.leading,spacing:7){
 Text("TURNAROUND").font(.system(size:42,weight:.black)).tracking(-1.7).foregroundStyle(Color(red:1,green:0.933,blue:0.859))
 Text("Drag it onto Applications to install.").font(.system(size:14,weight:.medium)).foregroundStyle(Color(red:1,green:0.933,blue:0.859).opacity(0.78))
 }.shadow(color:.black.opacity(0.7),radius:3,y:1).offset(x:38,y:80)
 Rectangle().fill(.linearGradient(colors:[.black,.white.opacity(0.5)],startPoint:.top,endPoint:.bottom)).frame(width:W,height:2.5).offset(y:W/3)
 Well().offset(x:180-98,y:258)
 Well().offset(x:540-98,y:258)
 Arrow().fill(Color(red:0.10,green:0.08,blue:0.06).opacity(0.82).shadow(.inner(color:.black,radius:2,y:1.5))).frame(width:88,height:44).shadow(color:.white.opacity(0.45),radius:0.4,y:1).offset(x:316,y:320)
 Screw(turn:28).offset(x:16,y:256);Screw(turn:-52).offset(x:W-28,y:256);Screw(turn:75).offset(x:16,y:436);Screw(turn:12).offset(x:W-28,y:436)
 }.frame(width:W,height:H).clipped()
 }
}
MainActor.assumeIsolated{
 for (s,n) in [(1.0,"cover.png"),(2.0,"cover@2x.png")]{
 let r=ImageRenderer(content:Cover());r.scale=s
 let b=NSBitmapImageRep(cgImage:r.cgImage!);b.size=NSSize(width:W,height:H)
 try! b.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:CommandLine.arguments[1]+"/"+n))
 }
}
