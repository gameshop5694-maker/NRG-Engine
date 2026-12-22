// NRG Engine iOS: Metal renderer + built-in Editor UI (v0.2)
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
@property (nonatomic) BOOL playing;
@property (nonatomic) uint32_t selectedId;
- (nrg::Engine*)engine;
- (void)addCube;
- (void)addSprite;
- (void)deleteSelected;
- (void)resetScene;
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
    int _counter;
}
- (nrg::Engine*)engine { return &_engine; }
- (void)addCube {
    _counter++;
    auto& e = _engine.scene().createEntity("Cube " + std::to_string(_counter));
    e.mesh = nrg::MeshType::Cube;
    e.transform.position = {-1.5f + (_counter % 4) * 1.0f, 0.2f, -0.5f};
    e.color = {0.3f, 0.6f, 0.95f, 1};
    _selectedId = e.id;
}
- (void)addSprite {
    _counter++;
    auto& e = _engine.scene().createEntity("Sprite " + std::to_string(_counter));
    e.mesh = nrg::MeshType::Sprite2D;
    e.transform.position = {-0.4f + (_counter % 4) * 0.25f, -0.6f, 0};
    e.transform.scale = {0.22f, 0.22f, 1};
    e.color = {0.95f, 0.8f, 0.2f, 1};
    _selectedId = e.id;
}
- (void)deleteSelected {
    if (_selectedId) _engine.scene().removeEntity(_selectedId);
    _selectedId = 0;
}
- (void)resetScene {
    _engine.scene().clear();
    _engine.loadSampleScene();
    _selectedId = 2;
}
- (instancetype)initWithView:(MTKView*)view {
    self = [super init];
    if (!self) return nil;
    _device = view.device;
    _queue = [_device newCommandQueue];
    _yaw = 0.6f; _pitch = 0.35f; _playing = NO; _selectedId = 2;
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
    if (_playing) _engine.update(dt);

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
        float boost = (e.id == _selectedId && !_playing) ? 1.35f : 1.0f;
        Uniforms u;
        for (int i = 0; i < 16; ++i) u.mvp[i] = mvp.m[i];
        u.color[0]=std::min(e.color.r*boost,1.0f);
        u.color[1]=std::min(e.color.g*boost,1.0f);
        u.color[2]=std::min(e.color.b*boost,1.0f);
        u.color[3]=e.color.a;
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

// ---------------- Editor UI ----------------
@interface NRGViewController : UIViewController
@end

@implementation NRGViewController {
    NRGRenderer* _renderer;
    CGPoint _lastTouch;
    UIScrollView* _hierarchy;
    UILabel* _inspectorTitle;
    UILabel* _status;
    UIButton* _playButton;
    NSMutableArray<UISlider*>* _sliders;
}

- (UIButton*)makeButton:(NSString*)title frame:(CGRect)f action:(SEL)a {
    UIButton* b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.frame = f;
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    b.backgroundColor = [UIColor colorWithWhite:0.22 alpha:0.92];
    b.layer.cornerRadius = 8;
    [b addTarget:self action:a forControlEvents:UIControlEventTouchUpInside];
    return b;
}
- (UILabel*)makeLabel:(NSString*)text frame:(CGRect)f size:(CGFloat)s {
    UILabel* l = [[UILabel alloc] initWithFrame:f];
    l.text = text;
    l.textColor = UIColor.whiteColor;
    l.font = [UIFont boldSystemFontOfSize:s];
    return l;
}
- (UIView*)panel:(CGRect)f {
    UIView* v = [[UIView alloc] initWithFrame:f];
    v.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.82];
    v.layer.cornerRadius = 12;
    return v;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    CGFloat W = self.view.bounds.size.width;
    CGFloat H = self.view.bounds.size.height;
    MTKView* view = [[MTKView alloc] initWithFrame:self.view.bounds
                                            device:MTLCreateSystemDefaultDevice()];
    view.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                            UIViewAutoresizingFlexibleHeight;
    view.depthStencilPixelFormat = MTLPixelFormatDepth32Float;
    view.preferredFramesPerSecond = 60;
    _renderer = [[NRGRenderer alloc] initWithView:view];
    view.delegate = _renderer;
    [self.view addSubview:view];

    // Top toolbar
    UIView* top = [self panel:CGRectMake(8, 48, W - 16, 86)];
    top.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [top addSubview:[self makeLabel:@"NRG ENGINE  Editor v0.2"
                              frame:CGRectMake(12, 6, 240, 24) size:16]];
    _status = [self makeLabel:@"EDIT MODE - drag scene to orbit camera"
                        frame:CGRectMake(12, 30, W - 40, 18) size:11];
    _status.textColor = UIColor.lightGrayColor;
    [top addSubview:_status];
    CGFloat bw = (W - 16 - 60) / 5.0;
    _playButton = [self makeButton:@"▶ Play"
                             frame:CGRectMake(12, 50, bw, 30)
                            action:@selector(togglePlay)];
    [top addSubview:_playButton];
    [top addSubview:[self makeButton:@"+ Cube"
                               frame:CGRectMake(16 + bw, 50, bw, 30)
                              action:@selector(addCube)]];
    [top addSubview:[self makeButton:@"+ 2D"
                               frame:CGRectMake(20 + bw*2, 50, bw, 30)
                              action:@selector(addSprite)]];
    [top addSubview:[self makeButton:@"Save"
                               frame:CGRectMake(24 + bw*3, 50, bw, 30)
                              action:@selector(saveScene)]];
    [top addSubview:[self makeButton:@"Load"
                               frame:CGRectMake(28 + bw*4, 50, bw, 30)
                              action:@selector(loadScene)]];
    [self.view addSubview:top];

    // Hierarchy (left)
    UIView* hierPanel = [self panel:CGRectMake(8, 142, 138, 218)];
    [hierPanel addSubview:[self makeLabel:@"Hierarchy"
                                    frame:CGRectMake(10, 6, 120, 20) size:13]];
    _hierarchy = [[UIScrollView alloc] initWithFrame:CGRectMake(4, 30, 130, 182)];
    [hierPanel addSubview:_hierarchy];
    [self.view addSubview:hierPanel];

    // Inspector (bottom)
    UIView* insp = [self panel:CGRectMake(8, H - 272, W - 16, 264)];
    insp.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                            UIViewAutoresizingFlexibleTopMargin;
    _inspectorTitle = [self makeLabel:@"Inspector"
                                frame:CGRectMake(12, 6, W - 140, 24) size:15];
    [insp addSubview:_inspectorTitle];
    [insp addSubview:[self makeButton:@"Delete"
                                frame:CGRectMake(W - 116, 6, 84, 28)
                               action:@selector(deleteSelected)]];
    NSArray<NSString*>* names = @[@"Pos X", @"Pos Y", @"Pos Z", @"Rot Y", @"Scale"];
    float mins[5] = {-3, -2, -3, 0, 0.1f};
    float maxs[5] = {3, 3, 3, 6.283f, 2.5f};
    _sliders = [NSMutableArray array];
    for (int i = 0; i < 5; i++) {
        CGFloat y = 42 + i * 34;
        [insp addSubview:[self makeLabel:names[i]
                                   frame:CGRectMake(12, y, 56, 24) size:12]];
        UISlider* s = [[UISlider alloc]
            initWithFrame:CGRectMake(72, y, W - 104, 24)];
        s.minimumValue = mins[i]; s.maximumValue = maxs[i]; s.tag = i;
        s.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [s addTarget:self action:@selector(sliderChanged:)
            forControlEvents:UIControlEventValueChanged];
        [insp addSubview:s];
        [_sliders addObject:s];
    }
    // Color row + reset
    NSArray<UIColor*>* colors = @[UIColor.systemRedColor, UIColor.systemGreenColor,
                                  UIColor.systemBlueColor, UIColor.systemOrangeColor,
                                  UIColor.systemPurpleColor, UIColor.whiteColor];
    for (int i = 0; i < 6; i++) {
        UIButton* b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.frame = CGRectMake(12 + i * 44, 216, 36, 32);
        b.backgroundColor = colors[i];
        b.layer.cornerRadius = 8; b.tag = i;
        [b addTarget:self action:@selector(colorTapped:)
            forControlEvents:UIControlEventTouchUpInside];
        [insp addSubview:b];
    }
    [insp addSubview:[self makeButton:@"Reset Scene"
                                frame:CGRectMake(W - 136, 216, 104, 32)
                               action:@selector(resetScene)]];
    [self.view addSubview:insp];

    [self refreshHierarchy];
    [self refreshInspector];
}

- (nrg::Entity*)selected {
    return _renderer.engine->scene().find(_renderer.selectedId);
}
- (void)refreshHierarchy {
    for (UIView* v in _hierarchy.subviews) [v removeFromSuperview];
    CGFloat y = 0;
    for (const auto& e : _renderer.engine->scene().entities()) {
        UIButton* b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.frame = CGRectMake(2, y, 126, 30);
        b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        [b setTitle:[NSString stringWithFormat:@"  %s", e.name.c_str()]
           forState:UIControlStateNormal];
        [b setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:12];
        b.backgroundColor = (e.id == _renderer.selectedId)
            ? [UIColor colorWithRed:0.15 green:0.4 blue:0.85 alpha:0.95]
            : [UIColor colorWithWhite:0.2 alpha:0.85];
        b.layer.cornerRadius = 6;
        b.tag = (NSInteger)e.id;
        [b addTarget:self action:@selector(hierarchyTapped:)
            forControlEvents:UIControlEventTouchUpInside];
        [_hierarchy addSubview:b];
        y += 34;
    }
    _hierarchy.contentSize = CGSizeMake(130, y);
}
- (void)refreshInspector {
    nrg::Entity* e = [self selected];
    if (!e) {
        _inspectorTitle.text = @"Inspector - nothing selected";
        return;
    }
    _inspectorTitle.text = [NSString stringWithFormat:@"Inspector - %s",
                            e->name.c_str()];
    _sliders[0].value = e->transform.position.x;
    _sliders[1].value = e->transform.position.y;
    _sliders[2].value = e->transform.position.z;
    _sliders[3].value = e->transform.rotationEuler.y;
    _sliders[4].value = e->transform.scale.x;
}
- (void)hierarchyTapped:(UIButton*)b {
    _renderer.selectedId = (uint32_t)b.tag;
    [self refreshHierarchy];
    [self refreshInspector];
}
- (void)sliderChanged:(UISlider*)s {
    nrg::Entity* e = [self selected];
    if (!e) return;
    switch (s.tag) {
        case 0: e->transform.position.x = s.value; break;
        case 1: e->transform.position.y = s.value; break;
        case 2: e->transform.position.z = s.value; break;
        case 3: e->transform.rotationEuler.y = s.value; break;
        case 4: {
            float old = e->transform.scale.x;
            float ratio = old > 0 ? s.value / old : 1;
            e->transform.scale.x *= ratio;
            e->transform.scale.y *= ratio;
            break;
        }
    }
}
- (void)colorTapped:(UIButton*)b {
    nrg::Entity* e = [self selected];
    if (!e) return;
    const float c[6][3] = {{0.9f,0.25f,0.2f},{0.25f,0.85f,0.35f},
                           {0.25f,0.5f,0.95f},{0.95f,0.55f,0.15f},
                           {0.65f,0.35f,0.9f},{0.95f,0.95f,0.95f}};
    e->color = {c[b.tag][0], c[b.tag][1], c[b.tag][2], 1};
}
- (void)togglePlay {
    _renderer.playing = !_renderer.playing;
    [_playButton setTitle:_renderer.playing ? @"■ Stop" : @"▶ Play"
                 forState:UIControlStateNormal];
    _status.text = _renderer.playing
        ? @"PLAY MODE - behaviours running"
        : @"EDIT MODE - drag scene to orbit camera";
    if (!_renderer.playing) [self refreshInspector];
}
- (void)addCube {
    [_renderer addCube];
    [self refreshHierarchy]; [self refreshInspector];
}
- (void)addSprite {
    [_renderer addSprite];
    [self refreshHierarchy]; [self refreshInspector];
}
- (void)deleteSelected {
    [_renderer deleteSelected];
    [self refreshHierarchy]; [self refreshInspector];
}
- (void)resetScene {
    [_renderer resetScene];
    [self refreshHierarchy]; [self refreshInspector];
    _status.text = @"Scene reset";
}
- (NSString*)scenePath {
    NSString* docs = NSSearchPathForDirectoriesInDomains(
        NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [docs stringByAppendingPathComponent:@"scene.json"];
}
- (void)saveScene {
    NSMutableArray* arr = [NSMutableArray array];
    for (const auto& e : _renderer.engine->scene().entities()) {
        [arr addObject:@{
            @"id": @(e.id), @"parent": @(e.parent),
            @"name": @(e.name.c_str()), @"mesh": @((int)e.mesh),
            @"pos": @[@(e.transform.position.x), @(e.transform.position.y),
                      @(e.transform.position.z)],
            @"rot": @[@(e.transform.rotationEuler.x),
                      @(e.transform.rotationEuler.y),
                      @(e.transform.rotationEuler.z)],
            @"scale": @[@(e.transform.scale.x), @(e.transform.scale.y),
                        @(e.transform.scale.z)],
            @"color": @[@(e.color.r), @(e.color.g), @(e.color.b), @(e.color.a)],
        }];
    }
    NSData* data = [NSJSONSerialization dataWithJSONObject:arr options:0 error:nil];
    BOOL ok = [data writeToFile:[self scenePath] atomically:YES];
    _status.text = ok ? @"Scene saved" : @"Save failed";
}
- (void)loadScene {
    NSData* data = [NSData dataWithContentsOfFile:[self scenePath]];
    if (!data) { _status.text = @"No saved scene"; return; }
    NSArray* arr = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![arr isKindOfClass:[NSArray class]]) { _status.text = @"Load failed"; return; }
    auto& scene = _renderer.engine->scene();
    scene.clear();
    NSMutableDictionary* idMap = [NSMutableDictionary dictionary];
    for (NSDictionary* d in arr) {
        auto& e = scene.createEntity([d[@"name"] UTF8String]);
        idMap[d[@"id"]] = @(e.id);
        e.mesh = (nrg::MeshType)[d[@"mesh"] intValue];
        e.transform.position = {[d[@"pos"][0] floatValue],
                                [d[@"pos"][1] floatValue],
                                [d[@"pos"][2] floatValue]};
        e.transform.rotationEuler = {[d[@"rot"][0] floatValue],
                                     [d[@"rot"][1] floatValue],
                                     [d[@"rot"][2] floatValue]};
        e.transform.scale = {[d[@"scale"][0] floatValue],
                             [d[@"scale"][1] floatValue],
                             [d[@"scale"][2] floatValue]};
        e.color = {[d[@"color"][0] floatValue], [d[@"color"][1] floatValue],
                   [d[@"color"][2] floatValue], [d[@"color"][3] floatValue]};
    }
    NSUInteger i = 0;
    for (auto& e : scene.entities()) {
        NSNumber* parent = idMap[arr[i][@"parent"]];
        if (parent) e.parent = [parent unsignedIntValue];
        i++;
    }
    _renderer.selectedId = scene.entities().empty()
        ? 0 : scene.entities().front().id;
    [self refreshHierarchy]; [self refreshInspector];
    _status.text = @"Scene loaded";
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
