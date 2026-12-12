#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <mach/mach.h>
#include <cmath>
#include <cstring>
#include <string>
#include <vector>
#include <mutex>
#include <thread>
#include <chrono>

typedef struct { float x, y, z; } GVec3;
typedef struct { float x, y, z, w; } GQuat;

static bool g_rd(uintptr_t a, void* o, size_t n) {
    if (!a || !n) return false;
    vm_size_t got = 0;
    return vm_read_overwrite(mach_task_self(), (vm_address_t)a,
                             (mach_vm_size_t)n, (mach_vm_address_t)o, &got) == KERN_SUCCESS
           && got == n;
}
template <typename T> static T g_get(uintptr_t a) { T v{}; g_rd(a, &v, sizeof(T)); return v; }

// ---------- il2cpp ----------
typedef void IL2Domain; typedef void IL2Image; typedef void IL2Class; typedef void IL2Obj;
typedef void IL2Type; typedef void IL2Method; typedef void IL2Field; typedef void IL2Array;

typedef IL2Domain* (*f_dom)(void);
typedef const void** (*f_asm)(IL2Domain*, size_t*);
typedef IL2Image* (*f_img)(const void*);
typedef const char* (*f_imgname)(IL2Image*);
typedef IL2Class* (*f_cls)(IL2Image*, const char*, const char*);
typedef const char* (*f_clsname)(IL2Class*);
typedef IL2Field* (*f_field)(IL2Class*, const char*);
typedef size_t (*f_foff)(IL2Field*);
typedef IL2Type* (*f_ctype)(IL2Class*);
typedef IL2Obj* (*f_tobj)(IL2Type*);
typedef IL2Method* (*f_meth)(IL2Class*, const char*, int);
typedef IL2Obj* (*f_invoke)(const IL2Method*, void*, void**, IL2Obj**);
typedef IL2Domain* (*f_attach)(IL2Domain*);

static f_dom P_dom; static f_asm P_asm; static f_img P_img; static f_imgname P_imgname;
static f_cls P_cls; static f_clsname P_clsname;
static f_field P_field; static f_foff P_foff; static f_ctype P_ctype; static f_tobj P_tobj;
static f_meth P_meth; static f_invoke P_invoke; static f_attach P_attach;
static IL2Domain* g_domain = nullptr;

#define LD(f, n) f = (decltype(f))dlsym(RTLD_DEFAULT, n)

static bool il2_load(void) {
    LD(P_dom, "il2cpp_domain_get"); LD(P_asm, "il2cpp_domain_get_assemblies");
    LD(P_img, "il2cpp_assembly_get_image"); LD(P_imgname, "il2cpp_image_get_name");
    LD(P_cls, "il2cpp_class_from_name"); LD(P_clsname, "il2cpp_class_get_name");
    LD(P_field, "il2cpp_class_get_field_from_name"); LD(P_foff, "il2cpp_field_get_offset");
    LD(P_ctype, "il2cpp_class_get_type"); LD(P_tobj, "il2cpp_type_get_object");
    LD(P_meth, "il2cpp_class_get_method_from_name"); LD(P_invoke, "il2cpp_runtime_invoke");
    LD(P_attach, "il2cpp_thread_attach");
    if (!P_dom || !P_asm || !P_cls || !P_meth || !P_invoke) return false;
    g_domain = P_dom();
    if (g_domain && P_attach) P_attach(g_domain);
    return g_domain != nullptr;
}
static IL2Image* il2_image(const char* name) {
    size_t n = 0; const void** a = P_asm(g_domain, &n); if (!a) return nullptr;
    size_t nl = strlen(name);
    for (size_t i = 0; i < n; ++i) {
        IL2Image* im = P_img(a[i]); if (!im) continue;
        const char* nm = P_imgname(im); if (!nm) continue;
        size_t ml = strlen(nm);
        if (!strcmp(nm, name)) return im;
        if (ml > nl && !strcmp(nm + ml - nl, name)) return im;
    }
    return nullptr;
}
static IL2Obj* il2_call(IL2Method* m, void* obj, void** p) {
    if (!m) return nullptr;
    IL2Obj* e = nullptr; IL2Obj* r = P_invoke(m, obj, p, &e);
    return e ? nullptr : r;
}
static int il2_len(IL2Array* a) { return a ? (int)g_get<int32_t>((uintptr_t)a + 0x18) : 0; }
static IL2Obj* il2_at(IL2Array* a, int i) {
    return a ? (IL2Obj*)g_get<uintptr_t>((uintptr_t)a + 0x20 + 8 * (uintptr_t)i) : nullptr;
}

// ---------- state ----------
static IL2Class* g_hero = nullptr; static IL2Method* g_find = nullptr; static IL2Obj* g_typeObj = nullptr;
static IL2Class* K_obj = nullptr; static IL2Class* K_comp = nullptr;
static IL2Class* K_tr = nullptr;  static IL2Class* K_cam = nullptr;
static IL2Method* M_getTr = nullptr; static IL2Method* M_getPos = nullptr; static IL2Method* M_setPos = nullptr;
static IL2Method* M_getRot = nullptr; static IL2Method* M_setRot = nullptr;
static IL2Method* M_camMain = nullptr; static IL2Method* M_camGetFov = nullptr; static IL2Method* M_camSetFov = nullptr;
static size_t O_team = 0, O_hp = 0, O_maxhp = 0, O_name = 0;
static bool g_ready = false;

struct GHero { GVec3 feet, head; float hp, dist; std::string name; bool vis; float hx, hy, fx, fy; };
static std::mutex g_mtx;
static std::vector<GHero> g_heroes;
static GVec3 g_campos; static GQuat g_camrot; static float g_camfov = 90; static bool g_camok = false;

static bool pref(const char* k, bool def) {
    NSUserDefaults* d = [NSUserDefaults standardUserDefaults];
    NSString* key = [NSString stringWithUTF8String:k];
    id v = [d objectForKey:key];
    return v ? [d boolForKey:key] : def;
}
static float preff(const char* k, float def) {
    NSUserDefaults* d = [NSUserDefaults standardUserDefaults];
    NSString* key = [NSString stringWithUTF8String:k];
    return [d objectForKey:key] ? [d floatForKey:key] : def;
}

static size_t find_off(IL2Class* k, const char* const* names, int n) {
    for (int i = 0; i < n; ++i) { IL2Field* f = P_field(k, names[i]); if (f) return P_foff(f); }
    return 0;
}

static void gm_resolve(void) {
    if (!il2_load()) return;
    IL2Image* cs = il2_image("Assembly-CSharp");
    IL2Image* core = il2_image("UnityEngine.CoreModule");
    if (!cs || !core) return;

    K_obj  = P_cls(core, "UnityEngine", "Object");
    K_comp = P_cls(core, "UnityEngine", "Component");
    K_tr   = P_cls(core, "UnityEngine", "Transform");
    K_cam  = P_cls(core, "UnityEngine", "Camera");
    if (!K_obj || !K_cam) return;

    M_getTr     = P_meth(K_comp, "get_transform", 0);
    M_getPos    = P_meth(K_tr, "get_position", 0);
    M_setPos    = P_meth(K_tr, "set_position", 1);
    M_getRot    = P_meth(K_tr, "get_rotation", 0);
    M_setRot    = P_meth(K_tr, "set_rotation", 1);
    M_camMain   = P_meth(K_cam, "get_main", 0);
    M_camGetFov = P_meth(K_cam, "get_fieldOfView", 0);
    M_camSetFov = P_meth(K_cam, "set_fieldOfView", 1);

    const char* cand[] = { "Hero", "HeroBase", "Unit", "BattlePlayer", "Character" };
    for (int i = 0; i < 5; ++i) {
        IL2Class* k = P_cls(cs, "", cand[i]); if (!k) continue;
        IL2Type* t = P_ctype ? P_ctype(k) : nullptr;
        IL2Obj* to = (t && P_tobj) ? P_tobj(t) : nullptr; if (!to) continue;
        IL2Method* m = P_meth(K_obj, "FindObjectsOfType", 1);
        if (!m) m = P_meth(K_obj, "FindObjectsByType", 1);
        if (!m) continue;
        void* p[1] = { to };
        IL2Obj* arr = il2_call(m, nullptr, p);
        if (arr && il2_len((IL2Array*)arr) > 0) {
            g_hero = k; g_find = m; g_typeObj = to;
            NSLog(@"[TIFFANY] hero class = %s", cand[i]);
            break;
        }
    }
    if (!g_hero || !g_find) { NSLog(@"[TIFFANY] hero class not found"); return; }

    const char* tn[] = { "team", "camp", "side", "TeamID", "teamId" };
    const char* hn[] = { "hp", "health", "Hp", "HP", "HpValue" };
    const char* mn[] = { "maxHp", "maxHealth", "max_hp", "HpMax", "hpMax" };
    const char* nn[] = { "name", "playerName", "heroName", "nickName" };
    O_team  = find_off(g_hero, tn, 5);
    O_hp    = find_off(g_hero, hn, 5);
    O_maxhp = find_off(g_hero, mn, 5);
    O_name  = find_off(g_hero, nn, 4);

    g_ready = true;
    NSLog(@"[TIFFANY] game ready team=%zu hp=%zu name=%zu", O_team, O_hp, O_name);
}

static GVec3 bx_vec(IL2Obj* o) { GVec3 v{}; if (o) g_rd((uintptr_t)o + 0x10, &v, sizeof(v)); return v; }
static GQuat bx_quat(IL2Obj* o) { GQuat q{0, 0, 0, 1}; if (o) g_rd((uintptr_t)o + 0x10, &q, sizeof(q)); return q; }
static float bx_f(IL2Obj* o, float d) { float v = d; if (o) g_rd((uintptr_t)o + 0x10, &v, sizeof(v)); return v; }

static std::string rd_name(uintptr_t str) {
    if (!str) return "";
    int len = g_get<int32_t>(str + 0x10);
    if (len <= 0 || len > 64) return "";
    std::string s((size_t)len, '?');
    for (int i = 0; i < len; ++i) {
        uint16_t c = g_get<uint16_t>(str + 0x14 + (uintptr_t)i * 2);
        if (c >= 32 && c < 127) s[i] = (char)c;
    }
    return s;
}

static bool w2s(const GVec3& p, int w, int h, float& ox, float& oy) {
    if (!g_camok) return false;
    GQuat q = g_camrot; GQuat inv{ -q.x, -q.y, -q.z, q.w };
    GVec3 d{ p.x - g_campos.x, p.y - g_campos.y, p.z - g_campos.z };
    float tx = 2 * (inv.y * d.z - inv.z * d.y);
    float ty = 2 * (inv.z * d.x - inv.x * d.z);
    float tz = 2 * (inv.x * d.y - inv.y * d.x);
    float rx = d.x + inv.w * tx + (inv.y * tz - inv.z * ty);
    float ry = d.y + inv.w * ty + (inv.z * tx - inv.x * tz);
    float rz = d.z + inv.w * tz + (inv.x * ty - inv.y * tx);
    if (rz < 1.f) return false;
    float th = tanf(g_camfov * 3.14159265f / 180.f * 0.5f);
    float asp = (float)w / (float)h;
    float nx = rx / (rz * th * asp), ny = ry / (rz * th);
    ox = (nx * 0.5f + 0.5f) * w;
    oy = (0.5f - ny * 0.5f) * h;
    return true;
}

static bool look_quat(const GVec3& from, const GVec3& to, GQuat& out) {
    float dx = to.x - from.x, dy = to.y - from.y, dz = to.z - from.z;
    float L = sqrtf(dx * dx + dy * dy + dz * dz);
    if (L < 1e-4f) return false;
    float fx = dx / L, fy = dy / L, fz = dz / L;
    float rx = fz, ry = 0, rz = -fx;
    float rl = sqrtf(rx * rx + rz * rz);
    if (rl < 1e-4f) { rx = 1; ry = 0; rz = 0; rl = 1; }
    rx /= rl; rz /= rl;
    float ux = fy * rz - fz * ry;
    float uy = fz * rx - fx * rz;
    float uz = fx * ry - fy * rx;
    float m00 = rx, m01 = ux, m02 = fx;
    float m10 = ry, m11 = uy, m12 = fy;
    float m20 = rz, m21 = uz, m22 = fz;
    float tr = m00 + m11 + m22;
    if (tr > 0) {
        float s = sqrtf(tr + 1.f) * 2.f;
        out.w = 0.25f * s; out.x = (m21 - m12) / s; out.y = (m02 - m20) / s; out.z = (m10 - m01) / s;
    } else if (m00 > m11 && m00 > m22) {
        float s = sqrtf(1.f + m00 - m11 - m22) * 2.f;
        out.w = (m21 - m12) / s; out.x = 0.25f * s; out.y = (m01 + m10) / s; out.z = (m02 + m20) / s;
    } else if (m11 > m22) {
        float s = sqrtf(1.f + m11 - m00 - m22) * 2.f;
        out.w = (m02 - m20) / s; out.x = (m01 + m10) / s; out.y = 0.25f * s; out.z = (m12 + m21) / s;
    } else {
        float s = sqrtf(1.f + m22 - m00 - m11) * 2.f;
        out.w = (m10 - m01) / s; out.x = (m02 + m20) / s; out.y = (m12 + m21) / s; out.z = 0.25f * s;
    }
    return true;
}

static void gm_tick(void) {
    if (!g_ready) return;
    bool espOn  = pref("TIFFANY_esp_enable", false);
    bool aimOn  = pref("TIFFANY_aim_enable", false);
    bool droneOn = pref("TIFFANY_drone_enable", false);
    float zoom = preff("TIFFANY_drone_zoom", 1.6f);
    float aimFov = preff("TIFFANY_aim_fov", 120.f);

    CGRect nb = [UIScreen mainScreen].nativeBounds;
    int sw = (int)nb.size.width, sh = (int)nb.size.height;
    if (sw <= 0 || sh <= 0) { sw = 1170; sh = 2532; }

    IL2Obj* cam = il2_call(M_camMain, nullptr, nullptr);
    IL2Obj* ctr = cam ? il2_call(M_getTr, cam, nullptr) : nullptr;
    if (ctr) {
        g_campos = bx_vec(il2_call(M_getPos, ctr, nullptr));
        g_camrot = bx_quat(il2_call(M_getRot, ctr, nullptr));
        float baseF = bx_f(il2_call(M_camGetFov, cam, nullptr), 90.f);
        if (droneOn) {
            float f = baseF * zoom;
            if (f < 40) f = 40; if (f > 130) f = 130;
            void* a[1] = { &f };
            il2_call(M_camSetFov, cam, a);
            g_camfov = f;
        } else {
            g_camfov = baseF;
        }
        g_camok = true;
    } else {
        g_camok = false;
    }

    std::vector<GHero> out;
    void* fp[1] = { g_typeObj };
    IL2Obj* arr = il2_call(g_find, nullptr, fp);
    int n = arr ? il2_len((IL2Array*)arr) : 0;
    if (n > 128) n = 128;
    for (int i = 0; i < n; ++i) {
        IL2Obj* h = il2_at((IL2Array*)arr, i); if (!h) continue;
        IL2Obj* tr = il2_call(M_getTr, h, nullptr); if (!tr) continue;
        GVec3 f = bx_vec(il2_call(M_getPos, tr, nullptr));
        if (f.x == 0 && f.y == 0 && f.z == 0) continue;
        GHero g;
        g.feet = f;
        g.head = GVec3{ f.x, f.y + 1.9f, f.z };
        g.hp = O_hp ? g_get<float>((uintptr_t)h + O_hp) : 100.f;
        float mx = O_maxhp ? g_get<float>((uintptr_t)h + O_maxhp) : 100.f;
        if (mx <= 0) mx = 100.f;
        if (g.hp <= 0) g.hp = mx;
        if (O_name) g.name = rd_name(g_get<uintptr_t>((uintptr_t)h + O_name));
        float dx = f.x - g_campos.x, dy = f.y - g_campos.y, dz = f.z - g_campos.z;
        g.dist = sqrtf(dx * dx + dy * dy + dz * dz) / 100.f;
        g.vis = false; g.hx = g.hy = g.fx = g.fy = 0;
        if (espOn && g_camok) {
            float hx, hy, fx2, fy2;
            if (w2s(g.head, sw, sh, hx, hy) && w2s(g.feet, sw, sh, fx2, fy2) && fy2 > hy) {
                g.hx = hx; g.hy = hy; g.fx = fx2; g.fy = fy2; g.vis = true;
            }
        }
        out.push_back(g);
    }

    if (aimOn && g_camok && ctr && !out.empty()) {
        GHero* best = nullptr; float bd = aimFov;
        for (auto& g : out) {
            if (!g.vis) continue;
            float cx = g.hx - sw * 0.5f, cy = g.hy - sh * 0.5f;
            float dd = sqrtf(cx * cx + cy * cy);
            if (dd < bd) { bd = dd; best = &g; }
        }
        if (best) {
            GQuat q;
            if (look_quat(g_campos, best->head, q)) {
                void* a[1] = { &q };
                il2_call(M_setRot, ctr, a);
            }
        }
    }

    { std::lock_guard<std::mutex> lk(g_mtx); g_heroes = std::move(out); }
}

static void gm_thread(void) {
    while (true) {
        if (!g_ready) gm_resolve();
        else gm_tick();
        std::this_thread::sleep_for(std::chrono::milliseconds(16));
    }
}

// ---------- overlay ----------
@interface GView : UIView @end
@implementation GView
- (void)drawRect:(CGRect)rect {
    CGContextRef c = UIGraphicsGetCurrentContext();
    if (!c) return;
    bool box = pref("TIFFANY_esp_box", true);
    bool nm  = pref("TIFFANY_esp_name", true);
    bool hp  = pref("TIFFANY_esp_health", true);
    bool ds  = pref("TIFFANY_esp_distance", true);
    bool ln  = pref("TIFFANY_esp_lines", true);
    bool master = pref("TIFFANY_esp_enable", false);
    if (!master) return;

    CGFloat scale = [UIScreen mainScreen].nativeScale;
    std::vector<GHero> copy;
    { std::lock_guard<std::mutex> lk(g_mtx); copy = g_heroes; }

    for (auto& g : copy) {
        if (!g.vis) continue;
        CGFloat x = g.hx / scale, y = g.hy / scale, fe = g.fy / scale;
        CGFloat h = fe - y; if (h < 4) continue;
        CGFloat w = h * 0.42f;
        CGFloat lx = x - w * 0.5f;

        if (box) {
            CGContextSetLineWidth(c, 1.5);
            CGContextSetRGBStrokeColor(c, 1, 1, 1, 0.9);
            CGContextStrokeRect(c, CGRectMake(lx, y, w, h));
        }
        if (hp) {
            float mx = 100.f, hpf = g.hp;
            if (hpf > mx) mx = hpf;
            CGFloat hh = h * (hpf / mx);
            CGContextSetRGBFillColor(c, 0, 0, 0, 0.55);
            CGContextFillRect(c, CGRectMake(lx - 8, y, 3, h));
            CGContextSetRGBFillColor(c, hpf / mx > 0.5 ? 0.1 : 1, hpf / mx > 0.5 ? 1 : 0.2, 0, 0.95);
            CGContextFillRect(c, CGRectMake(lx - 8, y + (h - hh), 3, hh));
        }
        if (ln) {
            CGContextSetRGBStrokeColor(c, 1, 1, 1, 0.25);
            CGContextSetLineWidth(c, 1);
            CGContextMoveToPoint(c, rect.size.width * 0.5f, rect.size.height);
            CGContextAddLineToPoint(c, x, fe);
            CGContextStrokePath(c);
        }
        if (nm && !g.name.empty()) {
            NSString* s = [NSString stringWithUTF8String:g.name.c_str()];
            if (s) [s drawAtPoint:CGPointMake(lx, y - 15)
                    withAttributes:@{ NSFontAttributeName: [UIFont boldSystemFontOfSize:11],
                                      NSForegroundColorAttributeName: [UIColor whiteColor] }];
        }
        if (ds) {
            NSString* s = [NSString stringWithFormat:@"%dM", (int)g.dist];
            [s drawAtPoint:CGPointMake(lx, y - 28)
             withAttributes:@{ NSFontAttributeName: [UIFont systemFontOfSize:10],
                               NSForegroundColorAttributeName: [UIColor yellowColor] }];
        }
    }
}
@end

@interface GLayer : NSObject
@property (nonatomic, strong) UIWindow* win;
@property (nonatomic, strong) GView* view;
@property (nonatomic, strong) CADisplayLink* link;
@end

@implementation GLayer
+ (instancetype)shared { static GLayer* s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [[GLayer alloc] init]; }); return s; }

- (UIWindow*)findWin {
    if (@available(iOS 13.0, *)) {
        for (UIScene* sc in [UIApplication sharedApplication].connectedScenes) {
            if ([sc isKindOfClass:[UIWindowScene class]] && sc.activationState == UISceneActivationStateForegroundActive) {
                UIWindowScene* ws = (UIWindowScene*)sc;
                for (UIWindow* w in ws.windows) if (w.isKeyWindow) return w;
                return ws.windows.firstObject;
            }
        }
    }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return [UIApplication sharedApplication].windows.firstObject;
#pragma clang diagnostic pop
}

- (void)start {
    UIWindow* w = [self findWin];
    if (!w) { dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                             dispatch_get_main_queue(), ^{ [self start]; }); return; }
    self.win = w;
    self.view = [[GView alloc] initWithFrame:w.bounds];
    self.view.backgroundColor = [UIColor clearColor];
    self.view.opaque = NO;
    self.view.userInteractionEnabled = NO;
    self.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [w insertSubview:self.view atIndex:0];

    self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
    [self.link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];

    static bool started = false;
    if (!started) { started = true; std::thread(gm_thread).detach(); }
}
- (void)tick:(CADisplayLink*)l { [self.view setNeedsDisplay]; }
@end

__attribute__((constructor))
static void GLayerBoot(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ [[GLayer shared] start]; });
}
