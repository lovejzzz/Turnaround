import Foundation
import Metal

// The format of the photographs of the media. A photograph is three pictures side by side: what lies under the cover, the light
// that falls on the cover, and the outline. The system's own HEIC takes some 25 ms to give one back however small it is, which
// a needle that has to glide cannot wait for. This one is made for the case: neighbouring photographs of a record that turns
// are nearly the same, so most are kept as the difference to one near them; three streams are read side by side, and the
// graphics card does the rest (the inverse cosine transform, colour and size).
//
// Each plane (brightness, and two of colour at half size) is cut in blocks of 16, which are transformed whole or as four of 8.
// The numbers are written with an adaptive binary range coder; what is likely is learnt from the neighbours in the block.

protocol GrainBits{
 mutating func bit(_ v:Int,_ c:Int)->Int // writes v and gives it back, or reads it
 mutating func raw(_ v:Int,_ n:Int)->Int
 static var writes:Bool{get}
}
/// How likely a 0 is here: the mean of one guess that learns fast and one that learns slowly.
struct GrainGuess{
 var a:UInt16=32768,b:UInt16=32768,n:UInt16=0
 @inline(__always) var p:UInt32{(UInt32(a)+UInt32(b))>>5} // of 4096
 @inline(__always) mutating func learn(_ one:Bool){
  let r=min(4,n+1),s=min(7,n+1);if n<7{n+=1}
  if one{a-=a>>r;b-=b>>s}else{a+=(65535-a)>>r;b+=(65535-b)>>s}
 }
}
struct GrainReader:GrainBits{
 static var writes:Bool{false}
 var at:UnsafePointer<UInt8>,end:UnsafePointer<UInt8>,range:UInt32=0xffffffff,code:UInt32=0,g:UnsafeMutablePointer<GrainGuess>
 init(_ d:UnsafePointer<UInt8>,_ n:Int,_ g:UnsafeMutablePointer<GrainGuess>){at=d;end=d+n;self.g=g;for _ in 0..<5{code=code<<8|next()}}
 @inline(__always) mutating func next()->UInt32{if at<end{let v=at.pointee;at+=1;return UInt32(v)};return 0}
 @inline(__always) mutating func bit(_:Int,_ c:Int)->Int{
  let bound=(range>>12)&*min(4064,max(32,g[c].p)),one=code>=bound
  if one{code&-=bound;range&-=bound}else{range=bound}
  g[c].learn(one)
  while range<1<<24{range=range<<8;code=code<<8|next()}
  return one ? 1:0
 }
 @inline(__always) mutating func raw(_:Int,_ n:Int)->Int{
  var v=0;for _ in 0..<n{range=range>>1;let one=code>=range;if one{code&-=range};v=v<<1|(one ? 1:0);if range<1<<24{range=range<<8;code=code<<8|next()}};return v
 }
}

enum Grain{
 /// Where the blocks of the three pictures and their planes lie, all in one large field.
 struct Plan{
  let w:Int,h:Int,bw:Int,bh:Int,cw:Int,ch:Int,cbw:Int,cbh:Int,across:Int,down:Int
  init(_ w:Int,_ h:Int){self.w=w;self.h=h;bw=(w+15)/16;bh=(h+15)/16;cw=(w+1)/2;ch=(h+1)/2;cbw=(cw+15)/16;cbh=(ch+15)/16;across=max(3*bw,6*cbw);down=bh+cbh}
  var blocks:Int{across*down}
  func plane(_ tile:Int,_ c:Int)->(x:Int,y:Int,w:Int,h:Int){c==0 ? (tile*bw,0,bw,bh):((c==1 ? tile:tile+3)*cbw,bh,cbw,cbh)}
 }
 static func zigzag(_ n:Int)->[Int]{(0..<n*n).sorted{a,b in let p=a%n+a/n,q=b%n+b/n;return p != q ? p<q:(p%2==0 ? a%n<b%n:a%n>b%n)}}
 static let z8=zigzag(8).map{UInt8($0)},z16=zigzag(16).map{UInt8($0)}
 static let guesses=2048
 // guesses: 0 inter, 8 split, 16 last (8 kinds of 48), 400 there at all (8 kinds of 32), 700 larger (8 kinds of 96)
 /// The numbers of one block of n by n.
 @inline(__always) static func numbers<B:GrainBits>(_ b:inout B,_ r:UnsafeMutablePointer<Int16>,_ n:Int,_ kind:Int,_ scan:UnsafePointer<UInt8>,_ mag:UnsafeMutablePointer<UInt8>){
  var count=0,cls=0
  if B.writes{for i in 0..<n*n where r[Int(scan[i])] != 0{count=i+1};if count>0{cls=Int.bitWidth-count.leadingZeroBitCount}}
  let L=16+kind*48;var node=1
  for k in 0..<4{node=node<<1|b.bit(cls>>(3-k)&1,L+node)}
  cls=node-16;if cls==0{return}
  if cls>1{
   let m=cls-1,rem=count-(1<<m);var v=0
   let h=b.bit(rem>>(m-1)&1,L+16+cls);v=h
   if m>1{let q=b.bit(rem>>(m-2)&1,L+26+cls*2+h);v=v<<1|q}
   if m>2{v=v<<(m-2)|b.raw(rem&((1<<(m-2))-1),m-2)}
   if !B.writes{count=1<<m|v}
  }else if !B.writes{count=1}
  if count>n*n{count=n*n}
  let w=n+2;memset(mag,0,w*w)
  let S=400+kind*32,G=700+kind*96
  var i=count-1
  while i>=0{
   let pos=Int(scan[i]),u=n==16 ? pos&15:pos&7,v=n==16 ? pos>>4:pos>>3,at=mag+v*w+u
   let a=Int(at[1])+Int(at[2])+Int(at[w])+Int(at[2*w])+Int(at[w+1]),near=min(5,(a+1)>>1),d=u+v,zone=d==0 ? 0:d<3 ? 1:d<7 ? 2:3
   var lv=B.writes ? Int(abs(r[pos])):0
   if i<count-1{if b.bit(lv != 0 ? 1:0,S+zone*6+near)==0{i-=1;continue}}
   let c=G+min(5,a>>1)*13+(d==0 ? 0:0);var k=1
   while k<14{if b.bit(lv>k ? 1:0,c+min(k-1,12))==0{break};k+=1}
   if k==14{ // the rest, as a number that says first how long it is
    var e=0;if B.writes{e=Int.bitWidth-(lv-13).leadingZeroBitCount-1}
    var m=0;while m<15{if b.raw(e>m ? 1:0,1)==0{break};m+=1}
    k=13+(1<<m|b.raw((lv-13)&((1<<m)-1),m))
   }
   lv=k;at.pointee=UInt8(min(lv,3))
   let minus=b.raw(r[pos]<0 ? 1:0,1);if !B.writes{r[pos]=Int16(truncatingIfNeeded:minus==1 ? -lv:lv)}
   i-=1
  }
 }
 /// One of the three pictures. `plan` says while writing how a block is to be kept; levels hold the finished numbers.
 static func tile<B:GrainBits>(_ b:inout B,_ p:Plan,_ tile:Int,_ levels:UnsafeMutablePointer<Int16>,_ split:UnsafeMutablePointer<UInt8>,_ key:(UnsafePointer<Int16>,UnsafePointer<UInt8>)?,_ inter:UnsafeMutablePointer<UInt8>?){
  withUnsafeTemporaryAllocation(of:Int16.self,capacity:256){rest in withUnsafeTemporaryAllocation(of:UInt8.self,capacity:400){mag in z8.withUnsafeBufferPointer{z8 in z16.withUnsafeBufferPointer{z16 in
   let r=rest.baseAddress!
   for c in 0..<3{
    let f=p.plane(tile,c),t=c==0 ? 0:1,wide=f.w*2+1
    withUnsafeTemporaryAllocation(of:Int32.self,capacity:wide*(f.h*2+1)){means in // the brightness of each 8 by 8, in half steps of a block of 16
     means.initialize(repeating:0);let M=means.baseAddress!
     @inline(__always) func guess(_ x:Int,_ y:Int)->Int32{ // of the place at x, y: the mean of left and above
      let l=M[(y+1)*wide+x],o=M[y*wide+x+1];return x==0 ? o:y==0 ? l:(l+o)/2}
     for y in 0..<f.h{var was=0;for x in 0..<f.w{
      let n=(f.y+y)*p.across+f.x+x,L=levels+n*256
      var like=0
      if let key{
       like=b.bit(Int(inter?[n] ?? 0),t*4+was);was=like
       if like==1{split[n]=key.1[n]}
      }
      if like==0{split[n]=UInt8(b.bit(Int(split[n]),8+t))}
      let four=split[n]==1,K=key.map{$0.0+n*256}
      for q in 0..<(four ? 4:1){
       let N=four ? 8:16,o=L+q*64,size=N*N,X=x*2+(q&1),Y=y*2+(q>>1)
       var dc:Int32=0;if like==0{let g=guess(X,Y);dc=four ? g/2:g}
       if B.writes{for i in 0..<size{r[i]=like==1 ? o[i]-K![q*64+i]:o[i]};if like==0{r[0]=Int16(truncatingIfNeeded:Int32(o[0])-dc)}}
       else{memset(r,0,size*2)}
       numbers(&b,r,N,(t*2+(four ? 1:0))*2+like,four ? z8.baseAddress!:z16.baseAddress!,mag.baseAddress!)
       if !B.writes{
        if like==1{let k=K!+q*64;for i in 0..<size{o[i]=k[i]&+r[i]}}
        else{memcpy(o,r,size*2);o[0]=Int16(truncatingIfNeeded:Int32(r[0])+dc)}
       }
       let mean=four ? Int32(o[0])*2:Int32(o[0])
       if four{M[(Y+1)*wide+X+1]=mean}else{for (i,j) in [(0,0),(1,0),(0,1),(1,1)]{M[(Y+1+j)*wide+X+1+i]=mean}}
      }
     }}
    }
   }
  }}}}
 }
 /// The numbers of a whole photograph. Behind the last block it is said for each block whether it is cut in four.
 static func read(_ d:UnsafeRawBufferPointer,_ p:Plan,_ levels:UnsafeMutablePointer<Int16>,_ split:UnsafeMutablePointer<UInt8>,_ key:(UnsafePointer<Int16>,UnsafePointer<UInt8>)?){
  guard d.count>12 else{return}
  let long=(0..<3).map{Int(d.loadUnaligned(fromByteOffset:$0*4,as:UInt32.self))},from=[12,12+long[0],12+long[0]+long[1]]
  guard from[2]+long[2]<=d.count else{return}
  let base=d.bindMemory(to:UInt8.self).baseAddress!
  DispatchQueue.concurrentPerform(iterations:3){k in
   withUnsafeTemporaryAllocation(of:GrainGuess.self,capacity:guesses){g in
    g.initialize(repeating:GrainGuess());var b=GrainReader(base+from[k],long[k],g.baseAddress!)
    tile(&b,p,k,levels,split,key,nil)
   }
  }
 }
}

/// Makes photographs out of the numbers, on the graphics card.
final class GrainPress{
 let queue:MTLCommandQueue
 private let device:MTLDevice,back:MTLComputePipelineState,lay:MTLComputePipelineState,smooth:MTLSamplerState
 private static var one:GrainPress?
 private static let door=NSLock()
 static func on(_ d:MTLDevice)->GrainPress?{door.lock();defer{door.unlock()};if one==nil{one=GrainPress(d)};return one}
 private init?(_ d:MTLDevice){
  guard let q=d.makeCommandQueue(),let l=try? d.makeLibrary(source:GrainPress.source,options:nil),let a=l.makeFunction(name:"back"),let b=l.makeFunction(name:"lay"),
  let x=try? d.makeComputePipelineState(function:a),let y=try? d.makeComputePipelineState(function:b) else{return nil}
  let s=MTLSamplerDescriptor();s.normalizedCoordinates=false;s.minFilter = .linear;s.magFilter = .linear;s.sAddressMode = .clampToEdge;s.tAddressMode = .clampToEdge
  device=d;queue=q;back=x;lay=y;smooth=d.makeSamplerState(descriptor:s)!
 }
 func develop(_ d:UnsafeRawBufferPointer,_ p:Grain.Plan,_ q:Float,_ scale:CGFloat,_ key:MTLBuffer?)->MTLTexture?{
  guard let levels=numbers(d,p,key) else{return nil}
  let w=Int(CGFloat(p.w)*scale),h=Int(CGFloat(p.h)*scale)
  let f=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.r16Float,width:p.across*16,height:p.down*16,mipmapped:false);f.usage=[.shaderRead,.shaderWrite];f.storageMode = .private
  let o=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:w*3,height:h,mipmapped:false);o.usage=[.shaderRead,.shaderWrite];o.storageMode = .private
  guard let field=device.makeTexture(descriptor:f),let out=device.makeTexture(descriptor:o),let b=queue.makeCommandBuffer(),let e=b.makeComputeCommandEncoder() else{return nil}
  var P=[Float(p.across),Float(p.bh),q,0,Float(p.w),Float(p.h),Float(w),Float(h),Float(p.bw*16),Float(p.cbw*16),Float(p.cw),Float(p.ch)]
  e.setComputePipelineState(back);e.setTexture(field,index:0);e.setBuffer(levels,offset:0,index:0);e.setBuffer(levels,offset:p.blocks*512,index:1);e.setBytes(&P,length:P.count*4,index:2)
  e.dispatchThreadgroups(MTLSize(width:p.across,height:p.down,depth:1),threadsPerThreadgroup:MTLSize(width:16,height:16,depth:1))
  e.setComputePipelineState(lay);e.setTexture(out,index:1);e.setSamplerState(smooth,index:0)
  e.dispatchThreads(MTLSize(width:w*3,height:h,depth:1),threadsPerThreadgroup:MTLSize(width:16,height:8,depth:1))
  e.endEncoding();b.commit();return out // nobody waits: what is drawn with it goes to the same queue, behind this
 }
 func numbers(_ d:UnsafeRawBufferPointer,_ p:Grain.Plan,_ key:MTLBuffer?)->MTLBuffer?{
  guard let levels=device.makeBuffer(length:p.blocks*513,options:.storageModeShared) else{return nil} // comes as zeros
  func parts(_ b:MTLBuffer)->(UnsafeMutablePointer<Int16>,UnsafeMutablePointer<UInt8>){(b.contents().bindMemory(to:Int16.self,capacity:p.blocks*256),(b.contents()+p.blocks*512).bindMemory(to:UInt8.self,capacity:p.blocks))}
  let (l,s)=parts(levels);Grain.read(d,p,l,s,key.map{let k=parts($0);return (UnsafePointer(k.0),UnsafePointer(k.1))});return levels
 }
 static func step(_ q:Float,_ u:Int,_ v:Int,_ n:Int,_ colour:Bool)->Float{q*(colour ? 1.3:1)*(1+1.4*Float(u+v)/Float(2*n))}
 private static let source="""
 #include <metal_stdlib>
 using namespace metal;
 kernel void back(texture2d<float,access::write> out [[texture(0)]],device const short*L [[buffer(0)]],device const uchar*S [[buffer(1)]],constant float*P [[buffer(2)]],
  uint2 g [[threadgroup_position_in_grid]],uint2 t [[thread_position_in_threadgroup]],uint2 at [[thread_position_in_grid]],threadgroup float*m [[threadgroup(0)]]){
  threadgroup float half_[256];
  const uint n=g.y*uint(P[0])+g.x;const bool four=S[n]==1;const int N=four?8:16;const float q=P[2]*(float(g.y)>=P[1]?1.3:1.0);
  const int2 o=four?int2(t.x&8,t.y&8):int2(0),i=int2(t)-o;device const short*l=L+n*256+(four?((o.y>>3)*2+(o.x>>3))*64:0);
  float s=0; // down: i.x is a frequency, i.y a place
  for(int v=0;v<N;v++){int k=l[v*N+i.x];if(k!=0)s+=float(k)*(1+1.4*float(i.x+v)/float(2*N))*(v==0?sqrt(.5):1.0)*cospi((2*i.y+1)*v/float(2*N));}
  half_[t.y*16+t.x]=s;threadgroup_barrier(mem_flags::mem_threadgroup);
  s=0;for(int u=0;u<N;u++)s+=half_[t.y*16+o.x+u]*(u==0?sqrt(.5):1.0)*cospi((2*i.x+1)*u/float(2*N));
  out.write(float4(s*q*2.0/float(N)/255.0),at);
 }
 kernel void lay(texture2d<float> f [[texture(0)]],texture2d<float,access::write> out [[texture(1)]],sampler s [[sampler(0)]],constant float*P [[buffer(2)]],uint2 at [[thread_position_in_grid]]){
  const float W=P[6],H=P[7];const int k=int(at.x)/int(W);const float2 p=float2(float(at.x)-k*W,at.y),by=float2(P[4],P[5])/float2(W,H);const int n=by.x>2?3:by.x>1.01?2:1;
  float3 all=0;
  for(int j=0;j<n;j++)for(int i=0;i<n;i++){
   const float2 q=(p+(float2(i,j)+.5)/n)*by,y=clamp(q,.5,float2(P[4],P[5])-.5),c=clamp(q*.5,.5,float2(P[10],P[11])-.5)+float2(0,P[1]*16);
   all+=float3(f.sample(s,y+float2(k*P[8],0)).r,f.sample(s,c+float2(k*P[9],0)).r,f.sample(s,c+float2((k+3)*P[9],0)).r);
  }
  all/=float(n*n);const float Y=all.x+.5,b=all.y,r=all.z;
  out.write(float4(saturate(float3(Y+1.402*r,Y-.344136*b-.714136*r,Y+1.772*b)),1),at);
 }
 """
}
