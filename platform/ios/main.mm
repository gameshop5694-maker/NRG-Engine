// NRG Engine iOS platform layer: UIKit + Metal renderer driving the C++ core.
#import <UIKit/UIKit.h>
#import <MetalKit/MetalKit.h>
#include "nrg/Engine.hpp"
#include <cmath>
#include <vector>

struct Vertex { float pos[3]; float shade; };
struct Uniforms { float mvp[16]; float color[4]; };

static const char* kShaderSource = R"MSL(
#include <metal_stdlib>
using namespace metal;
struct Uniforms { float4x4 mvp; float4 color; };
struct VertexIn { float3 position [[attribute(0)]]; float shade [[attribute(1)]]; };
struct VertexOut { float4 position [[position]]; float4 color; };
vertex VertexOut nrg_vertex(VertexIn in [[stage_in]],
                            constant Uniforms& u [[buffer(1)]]) {
    VertexOut out;
    out.position = u.mvp * float4(in.position, 1.0);
    out.color = float4(u.color.rgb * in.shade, u.color.a);
    return out;
}
fragment float4 nrg_fragment(VertexOut in [[stage_in]]) { return in.color; }
)MSL";

static std::vector<Vertex> makeCube() {
    // 6 faces x 2 triangles, per-face shade for simple lighting feel
    struct Face { float n[3]; float shade; };
    const Face faces[6] = {
        {{0,0,1},1.0f}, {{0,0,-1},0.55f}, {{1,0,0},0.8f},
        {{-1,0,0},0.65f}, {{0,1,0},0.95f}, {{0,-1,0},0.45f}};
    std::vector<Vertex> v;
    for (auto f : faces) {
        float u[3], w[3];
        if (std::fabs(f.n[1]) > 0.5f) { u[0]=1;u[1]=0;u[2]=0; w[0]=0;w[1]=0;w[2]=1; }
        else if (std::fabs(f.n[0]) > 0.5f) { u[0]=0;u[1]=0;u[2]=1; w[0]=0;w[1]=1;w[2]=0; }
        else { u[0]=1;u[1]=0;u[2]=0; w[0]=0;w[1]=1;w[2]=0; }
        const float corners[6][2] = {{-1,-1},{1,-1},{1,1},{-1,-1},{1,1},{-1,1}};
        for (auto c : corners) {
            Vertex vtx;
            for (int i = 0; i < 3; ++i)
                vtx.pos[i] = 0.5f * (f.n[i] + u[i]*c[0] + w[i]*c[1]);
            vtx.shade = f.shade;
            v.push_back(vtx);
        }
    }
    return v;
}

static std::vector<Vertex> makeQuad() {
    const float c[6][2] = {{-0.5f,-0.5f},{0.5f,-0.5f},{0.5f,0.5f},
                           {-0.5f,-0.5f},{0.5f,0.5f},{-0.5f,0.5f}};
    std::vector<Vertex> v;
    for (auto p : c) v.push_back({{p[0], p[1], 0}, 1.0f});
    return v;
}

@interface NRGRenderer : NSObject <MTKViewDelegate>
@property (nonatomic) float yaw;
@property (nonatomic) float pitch;
@end

@implementation NRGRenderer {
    id<MTLDevice> _device;
    id<MTLCommandQueue> _queue;
    id<MTLRenderPipelineState> _pipeline;
    id<MTLDepthStencilState> _depthOn;
    id<MTLDepthStencilState> _depthOff;
    id<MTLBuffer> _cubeBuffer;
    id<MTLBuffer> _quadBuffer;
    nrg::Engine _engine;
    double _lastTime;
}
- (instancetype)initWithView:(MTKView*)view {
    self = [super init];
    if (!self) return nil;
    _device = view.device;
    _queue = [_device newCommandQueue];
    _yaw = 0.6f; _pitch = 0.35f;
    _engine.loadSampleScene();

    NSError* error = nil;
    id<MTLLibrary> lib = [_device newLibraryWithSource:@(kShaderSource)
                                               options:nil error:&error];
    MTLVertexDescriptor* vd = [MTLVertexDescriptor new];
    vd.attributes[0].format = MTLVertexFormatFloat3;
    vd.attributes[0].offset = 0; vd.attributes[0].bufferIndex = 0;
    vd.attributes[1].format = MTLVertexFormatFloat;
    vd.attributes[1].offset = 12; vd.attributes[1].bufferIndex = 0;
    vd.layouts[0].stride = sizeof(Vertex);

    MTLRenderPipelineDescriptor* pd = [MTLRenderPipelineDescriptor new];
    pd.vertexFunction = [lib newFunctionWithName:@"nrg_vertex"];
    pd.fragmentFunction = [lib newFunctionWithName:@"nrg_fragment"];
    pd.vertexDescriptor = vd;
    pd.colorAttachments[0].pixelFormat = view.colorPixelFormat;
    pd.depthAttachmentPixelFormat = view.depthStencilPixelFormat;
    _pipeline = [_device newRenderPipelineStateWithDescriptor:pd error:&error];

    MTLDepthStencilDescriptor* dd = [MTLDepthStencilDescriptor new];
    dd.depthCompareFunction = MTLCompareFunctionLess;
    dd.depthWriteEnabled = YES;
    _depthOn = [_device newDepthStencilStateWithDescriptor:dd];
    dd.depthCompareFunction = MTLCompareFunctionAlways;
    dd.depthWriteEnabled = NO;
    _depthOff = [_device newDepthStencilStateWithDescriptor:dd];

    auto cube = makeCube(); auto quad = makeQuad();
    _cubeBuffer = [_device newBufferWithBytes:cube.data()
                                       length:cube.size()*sizeof(Vertex)
                                      options:MTLResourceStorageModeShared];
    _quadBuffer = [_device newBufferWithBytes:quad.data()
                                       length:quad.size()*sizeof(Vertex)
                                      options:MTLResourceStorageModeShared];
    _lastTime = CACurrentMediaTime();
    return self;
}
- (void)mtkView:(MTKView*)view drawableSizeWillChange:(CGSize)size {}
- (void)drawInMTKView:(MTKView*)view {
    double now = CACurrentMediaTime();
    float dt = (float)std::min(now - _lastTime, 0.05);
    _lastTime = now;
    _engine.update(dt);

    MTLRenderPassDescriptor* pass = view.currentRenderPassDescriptor;
    if (!pass) return;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0.05, 0.07, 0.12, 1);
    id<MTLCommandBuffer> cmd = [_queue commandBuffer];
    id<MTLRenderCommandEncoder> enc =
        [cmd renderCommandEncoderWithDescriptor:pass];
    [enc setRenderPipelineState:_pipeline];

    CGSize size = view.drawableSize;
    float aspect = size.height > 0 ? (float)(size.width / size.height) : 1;
    nrg::Vec3 eye = {std::sin(_yaw)*std::cos(_pitch)*6.0f,
                     std::sin(_pitch)*6.0f,
                     std::cos(_yaw)*std::cos(_pitch)*6.0f};
    nrg::Mat4 viewM = nrg::Mat4::lookAt(eye, {0,0,0}, {0,1,0});
    nrg::Mat4 proj = nrg::Mat4::perspective(1.05f, aspect, 0.1f, 100.0f);
    nrg::Mat4 ortho = nrg::Mat4::ortho(-1, 1, -1, 1, -1, 1);

    for (const auto& e : _engine.scene().entities()) {
        if (!e.visible || e.mesh == nrg::MeshType::None) continue;
        bool is2D = e.mesh == nrg::MeshType::Sprite2D;
        nrg::Mat4 world = _engine.scene().worldMatrix(e);
        nrg::Mat4 mvp = is2D ? (ortho * world) : (proj * viewM * world);
        Uniforms u;
        for (int i = 0; i < 16; ++i) u.mvp[i] = mvp.m[i];
        u.color[0]=e.color.r; u.color[1]=e.color.g;
        u.color[2]=e.color.b; u.color[3]=e.color.a;
        id<MTLBuffer> buf = (e.mesh == nrg::MeshType::Cube) ? _cubeBuffer : _quadBuffer;
        NSUInteger count = (e.mesh == nrg::MeshType::Cube) ? 36 : 6;
        [enc setDepthStencilState:is2D ? _depthOff : _depthOn];
        [enc setVertexBuffer:buf offset:0 atIndex:0];
        [enc setVertexBytes:&u length:sizeof(u) atIndex:1];
        [enc drawPrimitives:MTLPrimitiveTypeTriangle
                vertexStart:0 vertexCount:count];
    }
    [enc endEncoding];
    [cmd presentDrawable:view.currentDrawable];
    [cmd commit];
}
@end

@interface NRGViewController : UIViewController
@end
@implementation NRGViewController {
    NRGRenderer* _renderer;
    CGPoint _lastTouch;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    MTKView* view = [[MTKView alloc] initWithFrame:self.view.bounds
                                            device:MTLCreateSystemDefaultDevice()];
    view.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                            UIViewAutoresizingFlexibleHeight;
    view.depthStencilPixelFormat = MTLPixelFormatDepth32Float;
    view.preferredFramesPerSecond = 60;
    _renderer = [[NRGRenderer alloc] initWithView:view];
    view.delegate = _renderer;
    [self.view addSubview:view];

    UILabel* label = [[UILabel alloc] initWithFrame:CGRectMake(16, 54, 360, 60)];
    label.numberOfLines = 2;
    label.textColor = UIColor.whiteColor;
    label.font = [UIFont boldSystemFontOfSize:17];
    label.text = @"NRG Engine v0.1 (Native)\nC++ Core + Metal • 3D + 2D • drag to orbit";
    [self.view addSubview:label];
}
- (void)touchesBegan:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event {
    _lastTouch = [touches.anyObject locationInView:self.view];
}
- (void)touchesMoved:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event {
    CGPoint p = [touches.anyObject locationInView:self.view];
    _renderer.yaw -= (p.x - _lastTouch.x) * 0.01f;
    _renderer.pitch += (p.y - _lastTouch.y) * 0.01f;
    _renderer.pitch = MAX(-1.2f, MIN(1.2f, _renderer.pitch));
    _lastTouch = p;
}
@end

@interface NRGAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow* window;
@end
@implementation NRGAppDelegate
- (BOOL)application:(UIApplication*)app
    didFinishLaunchingWithOptions:(NSDictionary*)opts {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController = [NRGViewController new];
    [self.window makeKeyAndVisible];
    return YES;
}
@end

int main(int argc, char* argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil,
                                 NSStringFromClass([NRGAppDelegate class]));
    }
}
