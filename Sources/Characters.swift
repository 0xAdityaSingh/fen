import Metal
import SwiftUI

/// What a face is doing. Each character shows the same feelings in its own way.
struct Face: Equatable {
    var open = 1.0              // eyelids: 0 closed, 1 relaxed, more is wide-eyed
    var gaze = CGSize.zero      // -1...1; the head turns with it
    var joy = 0.0               // eyes squeezed into a smile
    var asleep = 0.0
    var brow = 0.0              // -1 worried, 1 determined
    var sway = 0.0              // -1...1, for ears
}

/// A character, rendered in 3D for exactly the pose it's in.
struct Creature: View, Animatable {
    var size: CGFloat
    var look: Look
    var face = Face()
    @Environment(\.displayScale) private var scale

    typealias Pair = AnimatablePair
    var animatableData: Pair<Pair<Pair<Double, Double>, Pair<Double, Double>>, Pair<Pair<Double, Double>, Double>> {
        get { .init(.init(.init(face.open, face.joy), .init(face.gaze.width, face.gaze.height)), .init(.init(face.asleep, face.brow), face.sway)) }
        set {
            face.open = newValue.first.first.first; face.joy = newValue.first.first.second
            face.gaze = .init(width: newValue.first.second.first, height: newValue.first.second.second)
            face.asleep = newValue.second.first.first; face.brow = newValue.second.first.second; face.sway = newValue.second.second
        }
    }
    var body: some View {
        Group {
            if let image = Studio.shared?.photograph(look, face, pixels: Int((size * max(2, scale)).rounded())) { Image(decorative: image, scale: 1).resizable().interpolation(.high) }
            else { Circle().fill(look.color).padding(size * 0.1) } // no graphics chip to draw with
        }
        .frame(width: size, height: size)
    }
}

/// Renders characters on the graphics chip. A pose is drawn once and kept, so holding still costs nothing.
@MainActor final class Studio {
    static let shared = Studio()

    private struct Pose: Hashable { var character: Look.Character, pixels: Int, values: [Int16] }
    private struct Input {
        var main: SIMD4<Float>, second: SIMD4<Float>, tip: SIMD4<Float>, glow: SIMD4<Float>
        var kind: Int32, size: Int32, samples: Int32, spare: Int32 = 0
        var yaw: Float, pitch: Float, open: Float, joy: Float, asleep: Float, brow: Float, sway: Float, gazeX: Float, gazeY: Float, spare2: Float = 0
    }
    private let device: MTLDevice, queue: MTLCommandQueue, pipeline: MTLComputePipelineState
    private var kept: [Pose: CGImage] = [:]
    private var order: [Pose] = []
    private var weight = 0
    private(set) var drawn = 0

    private init?() {
        guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue(), let f = try? d.makeLibrary(source: Studio.shader, options: nil).makeFunction(name: "render"), let p = try? d.makeComputePipelineState(function: f) else { return nil }
        device = d; queue = q; pipeline = p
    }

    func photograph(_ look: Look, _ face: Face, pixels: Int) -> CGImage? {
        // Steps too small to see share one picture.
        func step(_ v: Double, _ n: Double) -> Int16 { Int16((max(-2, min(2, v)) * n).rounded()) }
        let v = [step(face.open, 14), step(face.joy, 10), step(face.gaze.width, 16), step(face.gaze.height, 14), step(face.asleep, 8), step(face.brow, 8), step(face.sway, 8)]
        let pose = Pose(character: look.character, pixels: max(16, min(pixels, 640)), values: v)
        if let done = kept[pose] { return done }
        guard let image = draw(pose) else { return nil }
        kept[pose] = image
        order.append(pose)
        weight += pose.pixels * pose.pixels * 4
        while weight > 24_000_000, order.count > 1 { let old = order.removeFirst(); kept[old] = nil; weight -= old.pixels * old.pixels * 4 }
        return image
    }
    // Draws finish and copy their pixels before the next pose uses this texture.
    private var target: MTLTexture?
    private func renderTarget(_ n: Int) -> MTLTexture? {
        if let target, target.width == n { return target }
        let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: n, height: n, mipmapped: false)
        t.usage = .shaderWrite
        t.storageMode = .shared
        target = device.makeTexture(descriptor: t)
        return target
    }

    private func draw(_ p: Pose) -> CGImage? {
        let n = p.pixels, c = p.character.paint, v = p.values.map(Float.init)
        let gx = v[2] / 16, gy = v[3] / 14
        var u = Input(main: c.main, second: c.second, tip: c.tip, glow: c.glow, kind: p.character.kind, size: Int32(n), samples: n < 90 ? 3 : 2,
                      yaw: -0.10 - gx * 0.40, pitch: -gy * 0.24, open: v[0] / 14, joy: v[1] / 10, asleep: v[4] / 8, brow: v[5] / 8, sway: v[6] / 8, gazeX: gx, gazeY: gy)
        guard let texture = renderTarget(n), let commands = queue.makeCommandBuffer(), let e = commands.makeComputeCommandEncoder() else { return nil }
        e.setComputePipelineState(pipeline)
        e.setTexture(texture, index: 0)
        e.setBytes(&u, length: MemoryLayout<Input>.stride, index: 0)
        e.dispatchThreads(MTLSize(width: n, height: n, depth: 1), threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
        e.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        guard commands.status == .completed else { return nil }
        drawn += 1
        var bytes = Data(count: n * n * 4)
        bytes.withUnsafeMutableBytes { texture.getBytes($0.baseAddress!, bytesPerRow: n * 4, from: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0) }
        guard let provider = CGDataProvider(data: bytes as CFData) else { return nil }
        return CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

extension Look.Character {
    var animal: String { switch self { case .fen: "Fox"; case .bao: "Panda"; case .hoot: "Owl"; case .bruno: "Bear"; case .clover: "Bunny"; case .onyx: "Cat"; case .lotl: "Axolotl"; case .koa: "Koala"; case .pond: "Frog" } }
    /// The shader's number for each.
    fileprivate var kind: Int32 { switch self { case .fen: 0; case .bao: 2; case .hoot: 3; case .bruno: 4; case .clover: 5; case .onyx: 6; case .lotl: 7; case .koa: 8; case .pond: 9 } }
    /// Paint in linear light: coat, second color, ear tips, and the eyes.
    fileprivate var paint: (main: SIMD4<Float>, second: SIMD4<Float>, tip: SIMD4<Float>, glow: SIMD4<Float>) {
        func p(_ r: Float, _ g: Float, _ b: Float) -> SIMD4<Float> { .init(r, g, b, 1) }
        let coal = p(0.105, 0.109, 0.128), warm = p(0.97, 0.93, 0.86) // coal is soft enough to show on a dark desktop
        let coat: (SIMD4<Float>, SIMD4<Float>) = switch self {
        case .fen: (p(0.84, 0.245, 0.070), p(0.93, 0.87, 0.78))
        case .bao: (p(0.95, 0.935, 0.90), p(0.95, 0.935, 0.90))
        case .hoot: (p(0.335, 0.215, 0.145), p(0.80, 0.70, 0.565))
        case .bruno: (p(0.52, 0.315, 0.175), p(0.80, 0.665, 0.505))
        case .clover: (p(0.955, 0.90, 0.875), p(0.955, 0.90, 0.875))
        case .onyx: (p(0.120, 0.125, 0.150), p(0.06, 0.06, 0.075))
        case .lotl: (p(0.90, 0.49, 0.50), p(0.78, 0.215, 0.275))
        case .koa: (p(0.375, 0.435, 0.515), p(0.745, 0.745, 0.755))
        case .pond: (p(0.290, 0.490, 0.235), p(0.80, 0.82, 0.60))
        }
        return (coat.0, coat.1, coal, warm)
    }
}

extension Look {
    /// The accent that goes with the animal: halo, outlines, checkmarks.
    var color: Color {
        switch character {
        case .fen: Color(0xF2803F); case .bao: Color(0x7FA66A); case .hoot: Color(0xDDA04C); case .bruno: Color(0xC38F5A); case .clover: Color(0xE79A9C)
        case .onyx: Color(0x8C90A8); case .lotl: Color(0xF08A98); case .koa: Color(0x7E9DC2); case .pond: Color(0x79B067)
        }
    }
}

extension Studio {
    /// Shapes are distance fields under one big soft light. Matte all over: nothing here reflects.
    fileprivate static let shader = #"""
    #include <metal_stdlib>
    using namespace metal;
    struct U { float4 main, second, tip, glow; int kind, size, samples, spare; float yaw, pitch, open, joy, asleep, brow, sway, gx, gy, spare2; };
    static float ell(float3 p,float3 r){ float a=length(p/r),b=length(p/(r*r)); return a*(a-1.0)/b; }
    static float ell2(float2 p,float2 r){ float a=length(p/r),b=length(p/(r*r)); return a*(a-1.0)/max(b,1e-4); }
    static float rbox2(float2 p,float2 b,float r){ float2 q=abs(p)-b+r; return length(max(q,0.0))+min(max(q.x,q.y),0.0)-r; }
    static float smin(float a,float b,float k){ float h=max(k-abs(a-b),0.0)/k; return min(a,b)-h*h*k*0.25; }
    static float smax(float a,float b,float k){ return -smin(-a,-b,k); }
    static float seg(float2 p,float2 a,float2 b){ float2 q=p-a,d=b-a; return length(q-d*clamp(dot(q,d)/dot(d,d),0.0,1.0)); }
    static float2x2 rot(float a){ float c=cos(a),s=sin(a); return float2x2(c,-s,s,c); }

    // Fen's visor, seen from the front.
    static float glassOf(int k,float2 p){
      float2 q=float2(abs(p.x),p.y);
      if(k==2){ float2 e=rot(-0.42)*(q-float2(0.245,-0.03)); return smin(ell2(e,float2(0.185,0.235)),ell2(p-float2(0,-0.03),float2(0.17,0.085)),0.10); }        // panda: drooping patches
      if(k==3) return smin(length(q-float2(0.225,0.03))-0.262,1e3,0.01);                                                                                          // owl: two great discs
      if(k==4) return rbox2(p-float2(0,0.075),float2(0.455,0.175),0.175);                                                                                         // bear: a calm band
      if(k==5) return ell2(p-float2(0,-0.05),float2(0.435,0.285));                                                                                                // bunny: a soft oval
      if(k==6) return smax(ell2(float2(p.x,p.y+0.02-0.20*abs(p.x)+0.03),float2(0.525,0.215)),-1e3,0.01);                                                                          // cat: swept up at the corners
      if(k==7) return rbox2(p-float2(0,0.0),float2(0.525,0.205),0.205);                                                                                           // axolotl: wide and low
      if(k==8) return smin(ell2(q-float2(0.255,0.055),float2(0.215,0.195)),ell2(p-float2(0,0.10),float2(0.16,0.075)),0.08);                                       // koala: parted by the nose
      if(k==9) return length(q-float2(0.365,0.375))-0.185;                                                                                                        // frog: up on the domes
      return smin(ell2(q-float2(0.215,-0.05),float2(0.25,0.215)),ell2(p-float2(0,-0.13),float2(0.23,0.15)),0.10);
    }
    // distance; 0 body, 1 glass, 4 nose or beak
    static float2 map(constant U &u,float3 p){
      if(u.kind>=2){ int k=u.kind; float side=p.x<0.0?-1.0:1.0,worry=max(-u.brow,0.0),low=u.asleep; float3 a=float3(abs(p.x),p.y,p.z); float s,extra=1e3;
        if(k==2){ s=ell(p,float3(0.71,0.575,0.56)); float3 q=a-float3(0.475,0.415-0.05*(worry+low),-0.05); float e=length(q*float3(1,1,1.35))-0.205; s=smin(s,e,0.05); }
        if(k==3){ s=ell(p,float3(0.665,0.60,0.55)); float3 q=a-float3(0.385,0.375,0.03); q.xy=rot(-0.66+0.34*(worry+low)-u.sway*0.12*side)*q.xy; q.y-=0.085; s=smin(s,ell(q,float3(0.125,0.255,0.105)),0.18); extra=ell(p-float3(0,-0.175,0.535),float3(0.050,0.078,0.065)); }
        if(k==4){ s=ell(p,float3(0.71,0.575,0.56)); float3 q=a-float3(0.47,0.415-0.05*(worry+low),-0.05); float e=length(q*float3(1,1,1.35))-0.180; s=smin(s,e,0.07); s=smin(s,ell(p-float3(0,-0.265,0.40),float3(0.235,0.165,0.215)),0.10); extra=ell(p-float3(0,-0.215,0.602),float3(0.062,0.042,0.035)); }
        if(k==5){ s=ell(p,float3(0.660,0.560,0.555)); float3 q=a-float3(0.235,0.30,-0.05); q.xy=rot(-0.16-0.55*(worry*0.8+low)-u.sway*0.13*side)*q.xy; q.y-=0.37; q.x*=1.0+0.22*q.y; float e=ell(q,float3(0.168,0.465,0.125)); s=smin(s,e,0.17); }
        if(k==6){ s=ell(p,float3(0.69,0.545,0.55)); float3 q=a-float3(0.385,0.33,-0.02); q.xy=rot(-0.16-0.45*(worry+low*0.8)+max(u.brow,0.0)*0.1-u.sway*0.12*side)*q.xy; float h=clamp((q.y+0.12)/0.50,0.0,1.0); float wide=mix(0.275,0.030,h*h*0.35+h*0.65); float e=(length(float2(q.x,q.z*1.65))-wide)*0.78; e=smax(e,q.y-0.345,0.07); e=smax(e,-q.y-0.3,0.05); s=smin(s,e,0.16); }
        if(k==7){ s=ell(p,float3(0.72,0.520,0.53)); for(int i=0;i<3;i++){ float t=float(i)-1.0; float an=0.52-t*0.52-0.40*(worry+low)+u.sway*0.16*side; float2 b0=float2(0.57-abs(t)*0.05,0.11-t*0.185); float3 q=float3(a.xy-b0,p.z+0.06); q.xy=rot(an)*q.xy; q.x-=0.150; q.y-=0.8*q.x*q.x-0.010; s=smin(s,ell(q,float3(0.225-abs(t)*0.012,0.082,0.075)),0.085); } }
        if(k==8){ s=ell(p,float3(0.635,0.555,0.545)); float3 q=a-float3(0.605,0.265-0.05*(worry+low),-0.06); float e=length(q*float3(1.0,1.04,1.55))-0.292; s=smin(s,e,0.09); extra=ell(p-float3(0,-0.095,0.545),float3(0.088,0.140,0.065)); }
        if(k==9){ s=ell(p-float3(0,-0.10,0),float3(0.75,0.455,0.53)); s=smin(s,length(a-float3(0.365,0.335-0.03*low,0.13))-0.268,0.13); }
        float g=glassOf(k,p.xy),front=smoothstep(-0.05,0.12,p.z); if(k==9) front*=smoothstep(0.10,0.20,p.z);
        float in_=(1.0-smoothstep(-0.012,0.004,g))*front; s+=0.012*in_;
        return extra<s?float2(extra,4.0):float2(s,in_>0.5?1.0:0.0); }
      {
        float side=p.x<0.0?-1.0:1.0; float3 a=float3(abs(p.x),p.y,p.z);
        float s=ell(p,float3(0.68,0.53,0.54));
        // Ears lean with movement, fold when worried, and rest when asleep.
        float lean=0.42-u.sway*0.15*side-max(-u.brow,0.0)*0.52-u.asleep*0.46+max(u.brow,0.0)*0.12;
        float3 q=a-float3(0.463,0.298,-0.04); q.xy=rot(lean)*q.xy; q.y-=0.155;
        float ear=ell(q,float3(0.175,0.34,0.11));
        s=smin(s,ear,0.20);
        float g=glassOf(0,p.xy),front=smoothstep(-0.05,0.12,p.z),in_=(1.0-smoothstep(-0.012,0.004,g))*front;
        s+=0.012*in_;
        return float2(s,in_>0.5?1.0:0.0);
      }
    }
    static float3 nor(constant U &u,float3 p){ float2 e=float2(0.0014,-0.0014); return normalize(e.xyy*map(u,p+e.xyy).x+e.yyx*map(u,p+e.yyx).x+e.yxy*map(u,p+e.yxy).x+e.xxx*map(u,p+e.xxx).x); }

    static float occl(constant U &u,float3 p,float3 n){ float o=0.0,s=1.0; for(int i=1;i<=4;i++){ float h=0.03*float(i*i)*0.55+0.012; o+=(h-map(u,p+n*h).x)*s; s*=0.66; } return clamp(1.0-1.9*o,0.0,1.0); }
    static float shade(constant U &u,float3 p,float3 l){ float r=1.0,t=0.04; for(int i=0;i<26;i++){ float h=map(u,p+l*t).x; r=min(r,7.0*h/t); t+=clamp(h,0.04,0.16); if(r<0.01||t>1.5) break; } return clamp(r,0.0,1.0); }

    static float arc(float2 p,float w,float up,float th){ p.y*=up; float R=w*0.95; float2 q=p+float2(0,R*0.62); float a=clamp(atan2(q.x,q.y),-0.86,0.86); return length(q-R*float2(sin(a),cos(a)))-th; }
    // One eye. Shapes melt into each other, so a smile grows instead of switching.
    static float eye(constant U &u,float2 p,float s){
      if(u.kind>=2){ int k=u.kind; float2 c=float2(0.215,-0.03),z=float2(0.080,0.095); float slant=0.0;
        if(k==2){ c=float2(0.225,-0.045); z=float2(0.074,0.092); } if(k==3){ c=float2(0.225,0.03); z=float2(0.128,0.128); } if(k==4){ c=float2(0.215,0.075); z=float2(0.060,0.082); }
        if(k==5){ c=float2(0.190,-0.045); z=float2(0.075,0.118); } if(k==6){ c=float2(0.245,0.030); z=float2(0.098,0.080); slant=0.26; } if(k==7){ c=float2(0.295,0.0); z=float2(0.066,0.066); }
        if(k==8){ c=float2(0.250,0.05); z=float2(0.070,0.088); } if(k==9){ c=float2(0.365,0.375); z=float2(0.088,0.105); }
        float2 q=p-float2(c.x*s+u.gx*0.030,c.y-u.gy*0.026); float w=max(z.x*1.15,0.085),open=clamp(u.open,0.0,1.3);
        float up=arc(q-float2(0,0.012),w,1.0,0.024),down=arc(q+float2(0,0.028),w*0.92,-1.0,0.019); float2 r=z*float2(mix(1.12,1.0,min(open,1.0)),max(open,0.16));
        float2 e=rot(slant*s)*q; float d=ell2(e,r); if(abs(u.brow)>0.02){ float2 t=rot(u.brow*0.80*s)*q; d=max(d,t.y-r.y*(1.0-abs(u.brow)*0.55)); }
        if(k==3&&open>0.35) d=max(d,-(length(q-float2(u.gx*0.03,-u.gy*0.02))-0.058));
        d=mix(d,up,smoothstep(0.0,1.0,u.joy)); return mix(d,down,smoothstep(0.0,1.0,u.asleep)); }
      float2 q=p-float2(0.215*s+u.gx*0.030,-0.045-u.gy*0.026); float w=0.098,up=arc(q-float2(0,0.012),w,1.0,0.024),down=arc(q+float2(0,0.028),w*0.92,-1.0,0.019),open=clamp(u.open,0.0,1.3);
      float2 r=float2(0.0705,0.0936)*float2(mix(1.12,1.0,min(open,1.0)),max(open,0.16)); float d=ell2(q,r); if(abs(u.brow)>0.02){ float2 k=rot(u.brow*0.80*s)*q; d=max(d,k.y-r.y*(1.0-abs(u.brow)*0.55)); }
      d=mix(d,up,smoothstep(0.0,1.0,u.joy)); return mix(d,down,smoothstep(0.0,1.0,u.asleep));
    }
    static float3 surface(constant U &u,float3 p,float3 rd,float m){
      float3 n=nor(u,p),v=-rd,L=normalize(float3(-0.42,0.80,0.56)); float ao=occl(u,p,n);
      if(m==1.0){
        float3 lc=u.glow.rgb; float power=1.0-0.45*u.asleep,a=eye(u,p.xy,-1.0),b=eye(u,p.xy,1.0),d=min(a,b);
        float3 c=float3(0.0125,0.0130,0.0165)*(1.0+0.35*smoothstep(-0.4,0.4,p.y)); float g=(exp(-max(a,0.0)*30.0)+exp(-max(b,0.0)*30.0))*0.045;
        c+=lc*g*power; return mix(c,lc*power,1.0-smoothstep(-0.0035,0.0035,d));
      }
      if(m==4.0){ float3 a=u.kind==3?float3(0.86,0.42,0.10):float3(0.030,0.029,0.034); float dif=clamp((dot(n,L)+0.45)/1.45,0.0,1.0); return a*(0.42+dif*0.62)*mix(0.6,1.0,ao); }
      float sh=shade(u,p+n*0.006,L); float3 a;
      if(u.kind>=2){ float3 A=float3(abs(p.x),p.y,p.z); a=u.main.rgb;
        if(u.kind==2) a=mix(a,u.tip.rgb,smoothstep(0.010,0.018,ell(p,float3(0.71,0.575,0.56)))*step(0.14,p.y));
        if(u.kind==3){ float g=glassOf(3,p.xy); a=mix(a,u.second.rgb,smoothstep(0.066,0.058,g)*step(0.0,p.z)); }
        if(u.kind==4){ float z=ell(p-float3(0,-0.265,0.40),float3(0.245,0.175,0.225)); a=mix(a,u.second.rgb,smoothstep(0.010,0.002,z)); }

        if(u.kind==7){ a=mix(a,u.second.rgb,smoothstep(0.004,0.012,ell(p,float3(0.72,0.520,0.53))-0.030)); }
        if(u.kind==8){ a=mix(a,u.second.rgb,smoothstep(0.004,-0.004,length(A.xy-float2(0.600,0.262))-0.165)*smoothstep(0.004,0.012,ell(p,float3(0.635,0.555,0.545)))*step(-0.10,p.z)); }
        if(u.kind==9) a=mix(a,u.second.rgb,smoothstep(0.004,-0.004,p.y+0.205-0.09*p.x*p.x)); }
      else { float belly=smoothstep(0.006,-0.006,p.y+0.115+0.07*cos(p.x*3.2)-0.07); a=mix(u.main.rgb,u.second.rgb,belly); a=mix(a,u.tip.rgb,smoothstep(0.594,0.606,p.y+0.12*(abs(p.x)-0.35))*step(0.1,abs(p.x))); }
      float dif=clamp((dot(n,L)+0.55)/1.55,0.0,1.0); dif=mix(dif,dif*sh,0.35); float up=0.5+0.5*n.y;
      float3 c=a*(mix(float3(0.53,0.505,0.50),float3(0.66,0.66,0.665),up)*mix(0.66,1.0,ao)+float3(1.0,0.985,0.96)*dif*0.62);
      c+=a*pow(clamp(1.0-dot(n,v),0.0,1.0),3.0)*0.10; // a soft edge, like felt
      return c;
    }
    kernel void render(texture2d<float,access::write> out [[texture(0)]],constant U &u [[buffer(0)]],uint2 id [[thread_position_in_grid]]){
      float3 sum=0; float alpha=0; int n=u.samples; float cy=cos(u.yaw),sy=sin(u.yaw),cp=cos(u.pitch),sp=sin(u.pitch); // Framed so every animal sits in the middle and looks about the same size.
      const float mids[10]={0.115,0,0.020,0.045,0.015,0.270,0.055,-0.025,0.0,0.020},zooms[10]={0.800,1,0.800,0.780,0.800,0.890,0.785,0.885,0.900,0.810}; float mid=mids[u.kind],zoom=zooms[u.kind];
      for(int j=0;j<n;j++) for(int i=0;i<n;i++){
        float2 uv=((float2(id)+(float2(i,j)+0.5)/float(n))/float(u.size)*2.0-1.0)*float2(1,-1)*zoom;
        float3 ro=float3(0,0,5.2),rd=normalize(float3(uv/5.2,-1.0));
        ro.yz=float2(cp*ro.y-sp*ro.z,sp*ro.y+cp*ro.z); rd.yz=float2(cp*rd.y-sp*rd.z,sp*rd.y+cp*rd.z);
        ro=float3(cy*ro.x+sy*ro.z,ro.y,-sy*ro.x+cy*ro.z); rd=float3(cy*rd.x+sy*rd.z,rd.y,-sy*rd.x+cy*rd.z); ro.y+=mid;
        // Only inside a ball that holds the whole character.
        float3 oc=ro-float3(0,mid,0); float b=dot(oc,rd),q=b*b-dot(oc,oc)+1.35; if(q<0.0) continue; q=sqrt(q); float t=-b-q,far=-b+q,m=-1.0;
        for(int k=0;k<130;k++){ float2 h=map(u,ro+rd*t); if(h.x<0.0010){ m=h.y; break; } t+=h.x*0.66; if(t>far) break; }
        if(m<0.0) continue;
        float3 c=surface(u,ro+rd*t,rd,m);
        float lum=dot(c,float3(0.2126,0.7152,0.0722)),tl=lum*(1.0+lum/4.0)/(1.0+lum*0.58); c*=tl/max(lum,1e-4);  c/=1.0+max(max(c.r,max(c.g,c.b))-1.0,0.0)*0.9;
        sum+=pow(clamp(c,0.0,1.0),float3(1.0/2.2)); alpha+=1.0;
      }
      float k=1.0/float(n*n); out.write(float4(sum*k,alpha*k),id);
    }
    """#
}
