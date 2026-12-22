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
- (void)addNamed:(const char*)name mesh:(int)mesh;
- (void)duplicateSelected;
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
    id<MTLBuffer> _axisBuffer;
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
- (void)addNamed:(const char*)name mesh:(int)mesh {
    _counter++;
    auto& e = _engine.scene().createEntity(
        std::string(name) + " " + std::to_string(_counter));
    e.mesh = (nrg::MeshType)mesh;
    e.transform.position = {-1.0f + (_counter % 4) * 0.8f, 0.4f, 0};
    if (mesh == 2) { // Plane
        e.transform.rotationEuler = {-1.5708f, 0, 0};
        e.transform.scale = {3, 3, 1};
        e.transform.position.y = -0.8f;
    }
    e.color = {0.7f, 0.7f, 0.75f, 1};
    _selectedId = e.id;
}
- (void)duplicateSelected {
    nrg::Entity* src = _engine.scene().find(_selectedId);
    if (!src) return;
    nrg::Entity copy = *src;
    copy.onUpdate = nullptr;
    auto& e = _engine.scene().createEntity(copy.name + " Copy");
    e.parent = copy.parent;
    e.transform = copy.transform;
    e.transform.position.x += 0.6f;
    e.mesh = copy.mesh;
    e.color = copy.color;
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
    Vertex axis[6] = {{{0,0,0},1},{{1,0,0},1},{{0,0,0},1},
                      {{0,1,0},1},{{0,0,0},1},{{0,0,1},1}};
    _axisBuffer = [_device newBufferWithBytes:axis length:sizeof(axis)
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
    // Transform gizmo on selected entity (edit mode)
    if (!_playing && _selectedId) {
        const nrg::Entity* sel = _engine.scene().find(_selectedId);
        if (sel && sel->mesh != nrg::MeshType::Sprite2D) {
            nrg::Mat4 world = _engine.scene().worldMatrix(*sel);
            nrg::Mat4 mvp = proj * viewM * world *
                            nrg::Mat4::scaling({1.4f, 1.4f, 1.4f});
            const float axisColors[3][3] = {{1,0.2f,0.2f},{0.2f,1,0.2f},
                                            {0.3f,0.5f,1}};
            [enc setDepthStencilState:_depthOff];
            [enc setVertexBuffer:_axisBuffer offset:0 atIndex:0];
            for (int a = 0; a < 3; a++) {
                Uniforms u;
                for (int i = 0; i < 16; ++i) u.mvp[i] = mvp.m[i];
                u.color[0]=axisColors[a][0]; u.color[1]=axisColors[a][1];
                u.color[2]=axisColors[a][2]; u.color[3]=1;
                [enc setVertexBytes:&u length:sizeof(u) atIndex:1];
                [enc drawPrimitives:MTLPrimitiveTypeLine
                        vertexStart:a*2 vertexCount:2];
            }
        }
    }
    [enc endEncoding];
    [cmd presentDrawable:view.currentDrawable];
    [cmd commit];
}
@end

// ---------------- Editor UI (Unity/Unreal-style layout) ----------------
@interface NRGViewController : UIViewController
@end

@implementation NRGViewController {
    NRGRenderer* _renderer;
    CGPoint _lastTouch;
    UIView* _topBar;
    UIView* _leftPanel;
    UIView* _rightPanel;
    UIView* _bottomPanel;
    UIScrollView* _hierarchy;
    UILabel* _inspectorTitle;
    UILabel* _console;
    UIButton* _playButton;
    UIButton* _gameTabButton;
    NSMutableArray<UISlider*>* _sliders;
    NSMutableArray<UIButton*>* _toolButtons;
    BOOL _gameMode;
}

- (UIButton*)makeButton:(NSString*)title frame:(CGRect)f action:(SEL)a {
    UIButton* b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.frame = f;
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:[UIColor colorWithWhite:0.92 alpha:1]
            forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    b.backgroundColor = [UIColor colorWithWhite:0.23 alpha:1];
    b.layer.cornerRadius = 5;
    b.layer.borderWidth = 0.5;
    b.layer.borderColor = [UIColor colorWithWhite:0.38 alpha:1].CGColor;
    [b addTarget:self action:a forControlEvents:UIControlEventTouchUpInside];
    return b;
}
- (UILabel*)makeLabel:(NSString*)text frame:(CGRect)f size:(CGFloat)s {
    UILabel* l = [[UILabel alloc] initWithFrame:f];
    l.text = text;
    l.textColor = [UIColor colorWithWhite:0.92 alpha:1];
    l.font = [UIFont systemFontOfSize:s weight:UIFontWeightSemibold];
    return l;
}
- (UIView*)panel {
    UIView* v = [[UIView alloc] initWithFrame:CGRectZero];
    v.backgroundColor = [UIColor colorWithRed:0.13 green:0.13 blue:0.15 alpha:0.96];
    v.layer.borderWidth = 0.5;
    v.layer.borderColor = [UIColor colorWithWhite:0.32 alpha:1].CGColor;
    return v;
}
- (void)log:(NSString*)msg {
    _console.text = [NSString stringWithFormat:@"Console  ›  %@", msg];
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

    // ===== Top: menu bar + toolbar (Unity/Unreal style) =====
    _topBar = [self panel];
    NSArray<NSString*>* menus = @[@"File", @"Edit", @"GameObject",
                                  @"Component", @"Window", @"Help"];
    for (int i = 0; i < (int)menus.count; i++) {
        UIButton* m = [self makeButton:menus[i]
                                 frame:CGRectMake(8 + i * 86, 4, 82, 22)
                                action:@selector(menuTapped:)];
        m.backgroundColor = UIColor.clearColor;
        m.layer.borderWidth = 0;
        m.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        [_topBar addSubview:m];
    }
    UILabel* title = [self makeLabel:@"NRG ENGINE"
                               frame:CGRectMake(560, 4, 140, 22) size:13];
    title.textColor = [UIColor colorWithRed:0.35 green:0.75 blue:1 alpha:1];
    title.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [_topBar addSubview:title];

    _playButton = [self makeButton:@"▶"
                             frame:CGRectMake(8, 30, 44, 30)
                            action:@selector(togglePlay)];
    _playButton.backgroundColor = [UIColor colorWithRed:0.1 green:0.45
                                                   blue:0.2 alpha:1];
    [_topBar addSubview:_playButton];
    NSArray<NSString*>* tools = @[@"✥ Move", @"⟳ Rotate", @"⤢ Scale"];
    _toolButtons = [NSMutableArray array];
    for (int i = 0; i < 3; i++) {
        UIButton* t = [self makeButton:tools[i]
                                 frame:CGRectMake(60 + i * 92, 30, 88, 30)
                                action:@selector(toolTapped:)];
        t.tag = i;
        [_topBar addSubview:t];
        [_toolButtons addObject:t];
    }
    [_topBar addSubview:[self makeButton:@"Save Scene"
                                   frame:CGRectMake(344, 30, 96, 30)
                                  action:@selector(saveScene)]];
    [_topBar addSubview:[self makeButton:@"Load Scene"
                                   frame:CGRectMake(446, 30, 96, 30)
                                  action:@selector(loadScene)]];
    _gameTabButton = [self makeButton:@"Scene | Game"
                                frame:CGRectMake(550, 30, 110, 30)
                               action:@selector(toggleGameTab)];
    _gameTabButton.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [_topBar addSubview:_gameTabButton];
    [self.view addSubview:_topBar];
    [self selectTool:0];

    // ===== Left: Hierarchy =====
    _leftPanel = [self panel];
    [_leftPanel addSubview:[self makeLabel:@"▾ Hierarchy"
                                     frame:CGRectMake(10, 6, 150, 20) size:13]];
    [_leftPanel addSubview:[self makeLabel:@"SampleScene"
                                     frame:CGRectMake(10, 26, 150, 16) size:11]];
    _hierarchy = [[UIScrollView alloc] initWithFrame:CGRectZero];
    [_leftPanel addSubview:_hierarchy];
    [self.view addSubview:_leftPanel];

    // ===== Right: Inspector =====
    _rightPanel = [self panel];
    _inspectorTitle = [self makeLabel:@"Inspector"
                                frame:CGRectMake(10, 6, 220, 22) size:13];
    [_rightPanel addSubview:_inspectorTitle];
    [_rightPanel addSubview:[self makeLabel:@"▾ Transform"
                                      frame:CGRectMake(10, 32, 200, 18) size:12]];
    NSArray<NSString*>* names = @[@"Position X", @"Position Y", @"Position Z",
                                  @"Rotation Y", @"Scale"];
    float mins[5] = {-3, -2, -3, 0, 0.1f};
    float maxs[5] = {3, 3, 3, 6.283f, 2.5f};
    _sliders = [NSMutableArray array];
    for (int i = 0; i < 5; i++) {
        CGFloat y = 54 + i * 30;
        [_rightPanel addSubview:[self makeLabel:names[i]
                                          frame:CGRectMake(10, y, 76, 22)
                                           size:11]];
        UISlider* s = [[UISlider alloc] initWithFrame:CGRectMake(90, y, 140, 22)];
        s.minimumValue = mins[i]; s.maximumValue = maxs[i]; s.tag = i;
        [s addTarget:self action:@selector(sliderChanged:)
            forControlEvents:UIControlEventValueChanged];
        [_rightPanel addSubview:s];
        [_sliders addObject:s];
    }
    [_rightPanel addSubview:[self makeLabel:@"▾ Material"
                                      frame:CGRectMake(10, 208, 200, 18) size:12]];
    NSArray<UIColor*>* colors = @[UIColor.systemRedColor, UIColor.systemGreenColor,
                                  UIColor.systemBlueColor, UIColor.systemOrangeColor,
                                  UIColor.systemPurpleColor, UIColor.whiteColor];
    for (int i = 0; i < 6; i++) {
        UIButton* b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.frame = CGRectMake(10 + i * 38, 230, 32, 28);
        b.backgroundColor = colors[i];
        b.layer.cornerRadius = 5; b.tag = i;
        [b addTarget:self action:@selector(colorTapped:)
            forControlEvents:UIControlEventTouchUpInside];
        [_rightPanel addSubview:b];
    }
    [_rightPanel addSubview:[self makeButton:@"Duplicate"
                                       frame:CGRectMake(10, 266, 104, 30)
                                      action:@selector(duplicateSelected)]];
    [_rightPanel addSubview:[self makeButton:@"Delete"
                                       frame:CGRectMake(122, 266, 104, 30)
                                      action:@selector(deleteSelected)]];
    [self.view addSubview:_rightPanel];

    // ===== Bottom: Content Browser + Console =====
    _bottomPanel = [self panel];
    [_bottomPanel addSubview:[self makeLabel:@"Content Browser"
                                       frame:CGRectMake(10, 4, 160, 18) size:12]];
    NSArray<NSString*>* assets = @[@"🧊 Cube", @"🟦 Sprite 2D", @"⬜ Plane",
                                   @"💡 Light", @"🎥 Camera", @"◯ Empty"];
    for (int i = 0; i < (int)assets.count; i++) {
        UIButton* b = [self makeButton:assets[i]
                                 frame:CGRectMake(10 + i * 104, 24, 100, 34)
                                action:@selector(assetTapped:)];
        b.tag = i;
        [_bottomPanel addSubview:b];
    }
    _console = [self makeLabel:@"Console  ›  NRG Engine ready"
                         frame:CGRectMake(10, 62, 700, 16) size:11];
    _console.textColor = [UIColor colorWithWhite:0.65 alpha:1];
    _console.font = [UIFont monospacedSystemFontOfSize:11
                                                weight:UIFontWeightRegular];
    [_bottomPanel addSubview:_console];
    [self.view addSubview:_bottomPanel];

    [self refreshHierarchy];
    [self refreshInspector];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat W = self.view.bounds.size.width;
    CGFloat H = self.view.bounds.size.height;
    BOOL landscape = W > H;
    _topBar.frame = CGRectMake(0, 0, W, 66);
    if (_gameMode) {
        _leftPanel.hidden = YES; _rightPanel.hidden = YES;
        _bottomPanel.hidden = YES;
        return;
    }
    _leftPanel.hidden = NO; _rightPanel.hidden = NO; _bottomPanel.hidden = NO;
    if (landscape) {
        _leftPanel.frame = CGRectMake(0, 66, 178, H - 66 - 84);
        _rightPanel.frame = CGRectMake(W - 244, 66, 244, H - 66 - 84);
        _bottomPanel.frame = CGRectMake(0, H - 84, W, 84);
    } else {
        _leftPanel.frame = CGRectMake(0, 66, 150, 240);
        _rightPanel.frame = CGRectMake(0, H - 388, W, 304);
        _bottomPanel.frame = CGRectMake(0, H - 84, W, 84);
    }
    _hierarchy.frame = CGRectMake(4, 46,
                                  _leftPanel.bounds.size.width - 8,
                                  _leftPanel.bounds.size.height - 50);
    for (UISlider* s in _sliders) {
        CGRect f = s.frame;
        f.size.width = _rightPanel.bounds.size.width - 104;
        s.frame = f;
    }
}

- (nrg::Entity*)selected {
    return _renderer.engine->scene().find(_renderer.selectedId);
}
- (void)refreshHierarchy {
    for (UIView* v in _hierarchy.subviews) [v removeFromSuperview];
    CGFloat y = 0;
    for (const auto& e : _renderer.engine->scene().entities()) {
        UIButton* b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.frame = CGRectMake(2, y, 166, 27);
        b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        NSString* icon = e.mesh == nrg::MeshType::Cube ? @"🧊"
                       : e.mesh == nrg::MeshType::Sprite2D ? @"🟦"
                       : e.mesh == nrg::MeshType::Quad3D ? @"⬜" : @"◯";
        [b setTitle:[NSString stringWithFormat:@" %@ %s", icon, e.name.c_str()]
           forState:UIControlStateNormal];
        [b setTitleColor:[UIColor colorWithWhite:0.92 alpha:1]
                forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:12];
        b.backgroundColor = (e.id == _renderer.selectedId)
            ? [UIColor colorWithRed:0.16 green:0.38 blue:0.72 alpha:1]
            : UIColor.clearColor;
        b.layer.cornerRadius = 4;
        b.tag = (NSInteger)e.id;
        [b addTarget:self action:@selector(hierarchyTapped:)
            forControlEvents:UIControlEventTouchUpInside];
        [_hierarchy addSubview:b];
        y += 29;
    }
    _hierarchy.contentSize = CGSizeMake(170, y);
}
- (void)refreshInspector {
    nrg::Entity* e = [self selected];
    if (!e) { _inspectorTitle.text = @"Inspector"; return; }
    _inspectorTitle.text = [NSString stringWithFormat:@"Inspector — %s",
                            e->name.c_str()];
    _sliders[0].value = e->transform.position.x;
    _sliders[1].value = e->transform.position.y;
    _sliders[2].value = e->transform.position.z;
    _sliders[3].value = e->transform.rotationEuler.y;
    _sliders[4].value = e->transform.scale.x;
}
- (void)selectTool:(NSInteger)idx {
    for (UIButton* t in _toolButtons)
        t.backgroundColor = (t.tag == idx)
            ? [UIColor colorWithRed:0.16 green:0.38 blue:0.72 alpha:1]
            : [UIColor colorWithWhite:0.23 alpha:1];
}
- (void)toolTapped:(UIButton*)b {
    [self selectTool:b.tag];
    [self log:[NSString stringWithFormat:@"Tool: %@",
               [b titleForState:UIControlStateNormal]]];
}
- (void)menuTapped:(UIButton*)b {
    [self log:[NSString stringWithFormat:@"%@ menu (coming soon)",
               [b titleForState:UIControlStateNormal]]];
}
- (void)hierarchyTapped:(UIButton*)b {
    _renderer.selectedId = (uint32_t)b.tag;
    [self refreshHierarchy];
    [self refreshInspector];
    nrg::Entity* e = [self selected];
    if (e) [self log:[NSString stringWithFormat:@"Selected %s", e->name.c_str()]];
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
    [_playButton setTitle:_renderer.playing ? @"■" : @"▶"
                 forState:UIControlStateNormal];
    [self log:_renderer.playing ? @"Play mode — behaviours running"
                                : @"Edit mode"];
    if (!_renderer.playing) [self refreshInspector];
}
- (void)toggleGameTab {
    _gameMode = !_gameMode;
    if (_gameMode && !_renderer.playing) [self togglePlay];
    if (!_gameMode && _renderer.playing) [self togglePlay];
    [_gameTabButton setTitle:_gameMode ? @"Game — tap for Scene"
                                       : @"Scene | Game"
                    forState:UIControlStateNormal];
    [self.view setNeedsLayout];
}
- (void)assetTapped:(UIButton*)b {
    switch (b.tag) {
        case 0: [_renderer addCube]; break;
        case 1: [_renderer addSprite]; break;
        case 2: [_renderer addNamed:"Plane" mesh:2]; break;
        case 3: [_renderer addNamed:"Light" mesh:0]; break;
        case 4: [_renderer addNamed:"Camera" mesh:0]; break;
        default: [_renderer addNamed:"Empty" mesh:0]; break;
    }
    [self refreshHierarchy];
    [self refreshInspector];
    nrg::Entity* e = [self selected];
    if (e) [self log:[NSString stringWithFormat:@"Added %s", e->name.c_str()]];
}
- (void)duplicateSelected {
    [_renderer duplicateSelected];
    [self refreshHierarchy];
    [self refreshInspector];
    [self log:@"Duplicated"];
}
- (void)addNamed:(const char*)name mesh:(int)mesh {
    _counter++;
    auto& e = _engine.scene().createEntity(
        std::string(name) + " " + std::to_string(_counter));
    e.mesh = (nrg::MeshType)mesh;
    e.transform.position = {-1.0f + (_counter % 4) * 0.8f, 0.4f, 0};
    if (mesh == 2) { // Plane
        e.transform.rotationEuler = {-1.5708f, 0, 0};
        e.transform.scale = {3, 3, 1};
        e.transform.position.y = -0.8f;
    }
    e.color = {0.7f, 0.7f, 0.75f, 1};
    _selectedId = e.id;
}
- (void)duplicateSelected {
    nrg::Entity* src = _engine.scene().find(_selectedId);
    if (!src) return;
    nrg::Entity copy = *src;
    copy.onUpdate = nullptr;
    auto& e = _engine.scene().createEntity(copy.name + " Copy");
    e.parent = copy.parent;
    e.transform = copy.transform;
    e.transform.position.x += 0.6f;
    e.mesh = copy.mesh;
    e.color = copy.color;
    _selectedId = e.id;
}
- (void)deleteSelected {
    [_renderer deleteSelected];
    [self refreshHierarchy];
    [self refreshInspector];
    [self log:@"Deleted"];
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
    [self log:ok ? @"Scene saved" : @"Save failed"];
}
- (void)loadScene {
    NSData* data = [NSData dataWithContentsOfFile:[self scenePath]];
    if (!data) { [self log:@"No saved scene"]; return; }
    NSArray* arr = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![arr isKindOfClass:[NSArray class]]) { [self log:@"Load failed"]; return; }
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
    [self refreshHierarchy];
    [self refreshInspector];
    [self log:@"Scene loaded"];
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
