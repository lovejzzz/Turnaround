import AppKit
import SwiftUI
import simd

// What the window is made of. Every view that has a name says where it lies, in the small window and in full screen, so that
// it can travel from one place to the other by itself (see Flight).
struct PartKey:PreferenceKey{
 static var defaultValue:[String:Anchor<CGRect>]{[:]}
 static func reduce(value:inout [String:Anchor<CGRect>],nextValue:()->[String:Anchor<CGRect>]){value.merge(nextValue()){a,_ in a}}
}
enum Parts{
 /// Measured from the upper left corner of the window.
 private(set) static var now=[String:CGRect]()
 static func note(_ parts:[String:Anchor<CGRect>],_ box:GeometryProxy)->Color{now=parts.mapValues{box[$0].offsetBy(dx:0,dy:barHeight)};return .clear}
}
extension View{
 func part(_ name:String)->some View{transformAnchorPreference(key:PartKey.self,value:.bounds){$0[name]=$1}}
 func collectParts()->some View{backgroundPreferenceValue(PartKey.self){parts in GeometryReader{Parts.note(parts,$0)}.allowsHitTesting(false).accessibilityHidden(true)}}
}

/// The surfaces themselves, without anything on them. They grow with their panels instead of being pulled.
struct Surfaces{
 let skin:Int,length:CGFloat
 let metal:CGImage,size:CGSize,edge:CGImage,round:CGImage,glass:CGImage,line:CGImage
 /// The light bands of the bright metal follow the width of a panel; all other finishes have a grain of fixed size.
 var banded:Bool{skin==3}
 @MainActor static func draw(_ skin:Int,_ size:CGSize)->Surfaces?{
  func shot<V:View>(_ v:V)->CGImage?{let r=ImageRenderer(content:v.environment(\.caseID,skin).environment(\.colorScheme,.dark));r.scale=2;return r.cgImage}
  guard let metal=shot(Metal().frame(width:size.width,height:size.height)),let edge=shot(Rim(bottom:6).frame(width:40,height:40)),let round=shot(Rim(bottom:16).frame(width:40,height:40)),
   let glass=shot(Color.clear.frame(width:24,height:24).glassPanel().padding(2)),let line=shot(GlassEdge().frame(width:24,height:24)) else{return nil}
  return Surfaces(skin:skin,length:size.width,metal:metal,size:size,edge:edge,round:round,glass:glass,line:line)
 }
}

/// Lifts writing off the ground it stands on: what is left is only what differs from the ground above and below it.
func lifted(_ image:CGImage,_ area:CGRect)->CGImage?{
 let r=area.integral
 guard r.width>4,r.height>8,let cut=image.cropping(to:r) else{return nil}
 let w=cut.width,h=cut.height
 guard let ctx=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:image.colorSpace ?? CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue),let raw=ctx.data else{return nil}
 ctx.draw(cut,in:CGRect(x:0,y:0,width:w,height:h))
 let p=raw.bindMemory(to:UInt8.self,capacity:w*h*4)
 let floor:Float=0.07 // less than this is grain
 // the ground of every column, averaged over a few neighbours
 let grounds=(0..<w).map{x -> (SIMD3<Float>,SIMD3<Float>) in
  var top=SIMD3<Float>(),low=SIMD3<Float>(),n:Float=0
  for u in max(0,x-3)...min(w-1,x+3){for y in 0..<2{
   let a=4*(y*w+u),b=4*((h-1-y)*w+u)
   top+=SIMD3(Float(p[a]),Float(p[a+1]),Float(p[a+2]));low+=SIMD3(Float(p[b]),Float(p[b+1]),Float(p[b+2]));n+=1
  }}
  return (top/n,low/n)
 }
 for x in 0..<w{
  let (top,low)=grounds[x]
  for y in 0..<h{
   let i=4*(y*w+x),t=Float(y)/Float(h-1),g=simd_clamp(top+(low-top)*t,SIMD3(repeating:1),SIMD3(repeating:254)),c=SIMD3(Float(p[i]),Float(p[i+1]),Float(p[i+2]))
   let up=(c-g)/(SIMD3(repeating:255)-g),down=(g-c)/g
   let a=max(0,min(1,(max(up.max(),down.max())-floor)/(1-floor)))
   let f=simd_clamp(c-(1-a)*g,SIMD3(repeating:0),SIMD3(repeating:a*255))
   p[i]=UInt8(f.x);p[i+1]=UInt8(f.y);p[i+2]=UInt8(f.z);p[i+3]=UInt8(a*255)
  }
 }
 return ctx.makeImage()
}
