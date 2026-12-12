#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <mach/mach.h>
#include <cmath>
#include <cstdarg>
#include <cstdio>
#include <cstring>
#include <cctype>
#include <string>
#include <vector>
#include <map>
#include <algorithm>

// TIFFANY game module v3
// - diagnostic overlay (on-screen pages + Documents/tiffany_diag.txt)
// - ESP / Aim Assist / Drone View using il2cpp calls
// Reads the same keys the panel writes: TIFFANY_esp_* / TIFFANY_aim_* / TIFFANY_drone_*

typedef struct { float x, y, z; } GVec3;
typedef struct { float x, y, z, w; } GQuat;

static bool g_rd(uintptr_t a, void* o, size_t n) {
    if (!a || !n) return false;
    vm_size_t got = 0;
    return vm_read_overwrite(mach_task_self(), (vm_address_t)a,
                             (mach_vm_size_t)n, (mach_vm_address_t)o, &got) == KERN_SUCCESS && got == n;
}
template <typename T> static T g_get(uintptr_t a) { T v{}; g_rd(a, &v, sizeof(T)); return v; }

// ---------------- il2cpp ----------------
typedef void IL2Domain; typedef void IL2Image; typedef void IL2Class; typedef void IL2Obj;
typedef void IL2Type; typedef void IL2Method; typedef void IL2Field; typedef void IL2Array;

typedef IL2Domain* (*f_dom)(void);
typedef const void** (*f_asm)(IL2Domain*, size_t*);
typedef IL2Image* (*f_img)(const void*);
typedef const char* (*f_imgname)(IL2Image*);
typedef IL2Class* (*f_cls)(IL2Image*, const char*, const char*);
typedef const char* (*f_clsname)(IL2Class*);
typedef IL2Class* (*f_objcls)(IL2Obj*);
typedef IL2Field* (*f_field)(IL2Class*, const char*);
typedef size_t (*f_foff)(IL2Field*);
typedef IL2Type* (*f_ctype)(IL2Class*);
typedef IL2Obj* (*f_tobj)(IL2Type*);
typedef IL2Method* (*f_meth)(IL2Class*, const char*, int);
typedef IL2Obj* (*f_invoke)(const IL2Method*, void*, void**, IL2Obj**);
typedef IL2Domain* (*f_attach)(IL2Domain*);

static f_dom P_dom; static f_asm P_asm; static f_img P_img; static f_imgname P_imgname;
static f_cls P_cls; static f_clsname P_clsname; static f_objcls P_objcls;
static f_field P_field; static f_foff P_foff; static f_ctype P_ctype; static f_tobj P_tobj;
static f_meth P_meth; static f_invoke P_invoke; static f_attach P_attach;
static IL2Domain* g_domain = nullptr;

#define LD(f, n) f = (decltype(f))dlsym(RTLD_DEFAULT, n)

static bool il2_load(void) {
    LD(P_dom, "il2cpp_domain_get");
    LD(P_asm, "il2cpp_domain_get_assemblies");
    LD(P_img, "il2cpp_assembly_get_image");
    LD(P_imgname, "il2cpp_image_get_name");
    LD(P_cls, "il2cpp_class_from_name");
    LD(P_clsname, "il2cpp_class_get_name");
    LD(P_objcls, "il2cpp_object_get_class");
    LD(P_field, "il2cpp_class_get_field_from_name");
    LD(P_foff, "il2cpp_field_get_offset");
    LD(P_ctype, "il2cpp_class_get_type");
    LD(P_tobj, "il2cpp_type_get_object");
    LD(P_meth, "il2cpp_class_get_method_from_name");
    LD(P_invoke, "il2cpp_runtime_invoke");
    LD(P_attach, "il2cpp_thread_attach");
    if (!P_dom || !P_asm || !P_img || !P_cls || !P_meth || !P_invoke) return false;
    g_domain = P_dom();
    if (g_domain && P_attach) P_attach(g_domain);
    return g_domain != nullptr;
}

static int il2_len(IL2Array* a) { return a ? (int)g_get<int32_t>((uintptr_t)a + 0x18) : 0; }
static IL2Obj* il2_at(IL2Array* a, int i) {
    return a ? (IL2Obj*)g_get<uintptr_t>((uintptr_t)a + 0x20 + 8 * (uintptr_t)i) : nullptr;
}
static IL2Obj* il2_call(IL2Method* m, void* obj, void** p) {
    if (!m) return nullptr;
    IL2Obj* e = nullptr;
    IL2Obj* r = P_invoke(m, obj, p, &e);
    return e ? nullptr : r;
}

// ---------------- state ----------------
static IL2Image* g_core = nullptr;
static IL2Class *K_obj = nullptr, *K_comp = nullptr, *K_tr = nullptr, *K_cam = nullptr;
static IL2Method *M_getTr = nullptr, *M_getPos = nullptr, *M_setRot = nullptr, *M_getRot = nullptr;
static IL2Method *M_camMain = nullptr, *M_camAll = nullptr, *M_camGetFov = nullptr, *M_camSetFov = nullptr;
static IL2Method *M_find = nullptr, *M_findBy = nullptr;
static IL2Obj* g_objType = nullptr;
static IL2Class* g_heroCls = nullptr;
static IL2Obj* g_heroType = nullptr;
static size_t O_hp = 0, O_maxhp = 0, O_name = 0;
static int g_state = 0;
static float g_baseFov = 0;
static double g_t0 = 0, g_lastBoot = 0;

static std::string g_stage = "boot";
static std::vector<std::string> g_diag;

static void dlog(const char* fmt, ...) {
    char buf[512];
    va_list ap; va_start(ap, fmt); vsnprintf(buf, sizeof(buf), fmt, ap); va_end(ap);
    if (g_diag.size() < 120) g_diag.push_back(std::string(buf));
    NSLog(@"[TIFFANY] %s", buf);
}

static bool pref(const char* k, bool def) {
    NSString* key = [NSString stringWithUTF8String:k];
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:key];
    return v ? [[NSUserDefaults standardUserDefaults] boolForKey:key] : def;
}
static float preff(const char* k, float def) {
    NSString* key = [NSString stringWithUTF8String:k];
    return [[NSUserDefaults standardUserDefaults] objectForKey:key]
           ? [[NSUserDefaults standardUserDefaults] floatForKey:key] : def;
}
static std::string lower(std::string s) {
    for (auto& c : s) c = (char)tolower((unsigned char)c);
    return s;
}
static bool ci(const std::string& s, const char* t) {
    return lower(s).find(lower(std::string(t))) != std::string::npos;
}
static std::string cname(IL2Class* k) {
    const char* n = (k && P_clsname) ? P_clsname(k) : nullptr;
    return n ? std::string(n) : std::string("?");
}
static IL2Obj* type_of(IL2Class* k) {
    if (!k || !P_ctype || !P_tobj) return nullptr;
    IL2Type* t = P_ctype(k);
    return t ? P_tobj(t) : nullptr;
}
static IL2Obj* find_all(IL2Obj* typeObj, int* count) {
    *count = 0;
    if (!typeObj) return nullptr;
    if (M_find) {
        void* p[1] = { typeObj };
        IL2Obj* a = il2_call(M_find, nullptr, p);
        *count = il2_len((IL2Array*)a);
        return a;
    }
    if (M_findBy) {
        int32_t sm = 0;
        void* p[2] = { typeObj, &sm };
        IL2Obj* a = il2_call(M_findBy, nullptr, p);
        *count = il2_len((IL2Array*)a);
        return a;
    }
    return nullptr;
}

// ---------------- boot / discover ----------------
static void write_diag(void) {
    NSMutableString* s = [NSMutableString string];
    [s appendFormat:@"stage: %s\n", g_stage.c_str()];
    for (auto& l : g_diag) [s appendFormat:@"%s\n", l.c_str()];
    NSString* docs = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
    NSString* p = [docs stringByAppendingPathComponent:@"tiffany_diag.txt"];
    [s writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:nil];
    NSLog(@"[TIFFANY] diag -> %@", p);
}

static void boot_once(void) {
    g_diag.clear();
    dlog("esp:%d aim:%d drone:%d zoom:%.1f",
         pref("TIFFANY_esp_enable", false) ? 1 : 0,
         pref("TIFFANY_aim_enable", false) ? 1 : 0,
         pref("TIFFANY_drone_enable", false) ? 1 : 0,
         preff("TIFFANY_drone_zoom", 1.6f));

    if (!P_dom && !il2_load()) { g_stage = "no il2cpp symbols"; dlog("il2cpp: MISSING"); return; }
    dlog("il2cpp: ok");

    size_t n = 0;
    const void** asms = P_asm(g_domain, &n);
    dlog("images: %zu", n);

    g_core = nullptr;
    for (size_t i = 0; i < n; ++i) {
        IL2Image* im = P_img(asms[i]);
        if (!im) continue;
        const char* nm = P_imgname(im);
        if (nm && strstr(nm, "UnityEngine.CoreModule")) { g_core = im; break; }
    }
    if (!g_core) { g_stage = "no CoreModule"; dlog("core: MISSING"); return; }
    dlog("core: ok");

    K_obj  = P_cls(g_core, "UnityEngine", "Object");
    K_comp = P_cls(g_core, "UnityEngine", "Component");
    K_tr   = P_cls(g_core, "UnityEngine", "Transform");
    K_cam  = P_cls(g_core, "UnityEngine", "Camera");
    dlog("cls: obj=%d comp=%d tr=%d cam=%d", K_obj ? 1 : 0, K_comp ? 1 : 0, K_tr ? 1 : 0, K_cam ? 1 : 0);
    if (!K_obj || !K_cam) { g_stage = "no Object/Camera"; return; }

    M_getTr     = P_meth(K_comp, "get_transform", 0);
    M_getPos    = P_meth(K_tr, "get_position", 0);
    M_setRot    = P_meth(K_tr, "set_rotation", 1);
    M_getRot    = P_meth(K_tr, "get_rotation", 0);
    M_camMain   = P_meth(K_cam, "get_main", 0);
    M_camAll    = P_meth(K_cam, "get_allCameras", 0);
    M_camGetFov = P_meth(K_cam, "get_fieldOfView", 0);
    M_camSetFov = P_meth(K_cam, "set_fieldOfView", 1);
    M_find      = P_meth(K_obj, "FindObjectsOfType", 1);
    M_findBy    = P_meth(K_obj, "FindObjectsByType", 2);
    dlog("meth: tr=%d pos=%d rot=%d find=%d findBy=%d cam=%d",
         M_getTr ? 1 : 0, M_getPos ? 1 : 0, M_getRot ? 1 : 0,
         M_find ? 1 : 0, M_findBy ? 1 : 0, M_camMain ? 1 : 0);

    // camera sanity: does invoke work at all?
    IL2Obj* cam = M_camMain ? il2_call(M_camMain, nullptr, nullptr) : nullptr;
    int all = 0;
    if (M_camAll) all = il2_len((IL2Array*)il2_call(M_camAll, nullptr, nullptr));
    dlog("cam: main=%d all=%d", cam ? 1 : 0, all);
    if (cam) {
        IL2Obj* ctr = M_getTr ? il2_call(M_getTr, cam, nullptr) : nullptr;
        if (ctr && M_getPos) {
            GVec3 cp = { 0, 0, 0 };
            g_rd((uintptr_t)il2_call(M_getPos, ctr, nullptr) + 0x10, &cp, sizeof(cp));
            float fov = 0;
            if (M_camGetFov) g_rd((uintptr_t)il2_call(M_camGetFov, cam, nullptr) + 0x10, &fov, sizeof(fov));
            if (g_baseFov <= 0 && fov > 1) g_baseFov = fov;
            dlog("campos: %.0f,%.0f,%.0f fov:%.0f", cp.x, cp.y, cp.z, fov);
        }
    }

    g_objType = type_of(K_obj);
    if (!g_objType) dlog("type(obj): NULL");
    int cnt = 0;
    IL2Obj* arr = find_all(g_objType, &cnt);
    dlog("objects: %d", cnt);
    if (!arr || cnt <= 0) { g_stage = "FindObjectsOfType=0"; write_diag(); return; }

    // histogram of live object classes
    std::map<IL2Class*, int> hist;
    int scan = cnt > 6000 ? 6000 : cnt;
    for (int i = 0; i < scan; ++i) {
        IL2Obj* o = il2_at((IL2Array*)arr, i);
        if (!o) continue;
        IL2Class* k = P_objcls ? P_objcls(o) : nullptr;
        if (k) hist[k]++;
    }
    std::vector<std::pair<IL2Class*, int>> v(hist.begin(), hist.end());
    std::sort(v.begin(), v.end(), [](const std::pair<IL2Class*, int>& a, const std::pair<IL2Class*, int>& b) {
        return a.second > b.second;
    });
    dlog("classes live: %zu", v.size());
    for (size_t i = 0; i < v.size() && i < 14; ++i)
        dlog(" %d x %s", v[i].second, cname(v[i].first).c_str());

    // pick a hero-ish class
    IL2Class* pick = nullptr;
    int pickCnt = 0;
    for (auto& e : v) {
        std::string nm = cname(e.first);
        if (e.second < 2) continue;
        if (ci(nm, "data") || ci(nm, "config") || ci(nm, "effect") ||
            ci(nm, "skin") || ci(nm, "info") || ci(nm, "manager")) continue;
        if (ci(nm, "hero") && e.second <= 80) { pick = e.first; pickCnt = e.second; break; }
    }
    if (!pick) {
        for (auto& e : v) {
            std::string nm = cname(e.first);
            if (e.second < 2) continue;
            if (ci(nm, "data") || ci(nm, "config") || ci(nm, "effect") ||
                ci(nm, "skin") || ci(nm, "info") || ci(nm, "manager")) continue;
            if ((ci(nm, "actor") || ci(nm, "character") || ci(nm, "unit") ||
                 ci(nm, "player") || ci(nm, "battle")) && e.second <= 80) {
                pick = e.first; pickCnt = e.second; break;
            }
        }
    }
    if (!pick) { g_stage = "no hero class"; dlog("RESULT: no hero class"); write_diag(); return; }

    g_heroCls = pick;
    g_heroType = type_of(pick);
    dlog("HERO: %s n=%d type=%d", cname(pick).c_str(), pickCnt, g_heroType ? 1 : 0);

    const char* hn[] = { "hp", "health", "Hp", "HP", "HpValue", "curHp" };
    const char* mn[] = { "maxHp", "maxHealth", "max_hp", "HpMax", "hpMax" };
    const char* nn[] = { "name", "playerName", "heroName", "nickName" };
    for (int i = 0; i < 6 && !O_hp; ++i) { IL2Field* f = P_field(pick, hn[i]); if (f) O_hp = P_foff(f); }
    for (int i = 0; i < 5 && !O_maxhp; ++i) { IL2Field* f = P_field(pick, mn[i]); if (f) O_maxhp = P_foff(f); }
    for (int i = 0; i < 4 && !O_name; ++i) { IL2Field* f = P_field(pick, nn[i]); if (f) O_name = P_foff(f); }
    dlog("fields: hp=%zu max=%zu name=%zu", O_hp, O_maxhp, O_name);

    g_state = 2;
    g_stage = "READY";
    dlog("RESULT: ready (%s)", cname(pick).c_str());
    write_diag();
}

// ---------------- frame ----------------
static GVec3 bx_vec(IL2Obj* o) {
    GVec3 v{};
    if (o) g_rd((uintptr_t)o + 0x10, &v, sizeof(v));
    return v;
}
static GQuat bx_quat(IL2Obj* o) {
    GQuat q{ 0, 0, 0, 1 };
    if (o) g_rd((uintptr_t)o + 0x10, &q, sizeof(q));
    return q;
}
static float bx_f(IL2Obj* o, float d) {
    float v = d;
    if (o) g_rd((uintptr_t)o + 0x10, &v, sizeof(v));
    return v;
}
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

struct GHero { GVec3 feet, head; float hp; float dist; std::string name; bool vis; float hx, hy, fx, fy; };
static std::vector<GHero> g_heroes;
static GVec3 g_campos;
static GQuat g_camrot;
static float g_camfov = 90;
static bool g_camok = false;
static int g_objcount = 0, g_drawn = 0;

static bool w2s(const GVec3& p, int w, int h, float& ox, float& oy) {
    if (!g_camok) return false;
    GQuat inv{ -g_camrot.x, -g_camrot.y, -g_camrot.z, g_camrot.w };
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
    ox = (rx / (rz * th * asp) * 0.5f + 0.5f) * w;
    oy = (0.5f - ry / (rz * th) * 0.5f) * h;
    return true;
}
static bool look_quat(const GVec3& from, const GVec3& to, GQuat& o) {
    float dx = to.x - from.x, dy = to.y - from.y, dz = to.z - from.z;
    float L = sqrtf(dx * dx + dy * dy + dz * dz);
    if (L < 1e-4f) return false;
    float fx = dx / L, fy = dy / L, fz = dz / L;
    float rx = fz, rz = -fx, rl = sqrtf(rx * rx + rz * rz);
    if (rl < 1e-4f) { rx = 1; rz = 0; rl = 1; }
    rx /= rl; rz /= rl;
    float ry = 0;
    float ux = fy * rz - fz * ry, uy = fz * rx - fx * rz, uz = fx * ry - fy * rx;
    float m00 = rx, m01 = ux, m02 = fx;
    float m10 = ry, m11 = uy, m12 = fy;
    float m20 = rz, m21 = uz, m22 = fz;
    float tr = m00 + m11 + m22;
    if (tr > 0) { float s = sqrtf(tr + 1.f) * 2.f; o.w = .25f * s; o.x = (m21 - m12) / s; o.y = (m02 - m20) / s; o.z = (m10 - m01) / s; }
    else if (m00 > m11 && m00 > m22) { float s = sqrtf(1.f + m00 - m11 - m22) * 2.f; o.w = (m21 - m12) / s; o.x = .25f * s; o.y = (m01 + m10) / s; o.z = (m02 + m20) / s; }
    else if (m11 > m22) { float s = sqrtf(1.f + m11 - m00 - m22) * 2.f; o.w = (m02 - m20) / s; o.x = (m01 + m10) / s; o.y = .25f * s; o.z = (m12 + m21) / s; }
    else { float s = sqrtf(1.f + m22 - m00 - m11) * 2.f; o.w = (m10 - m01) / s; o.x = (m02 + m20) / s; o.y = (m12 + m21) / s; o.z = .25f * s; }
    return true;
}

static void gm_frame(void) {
    bool espOn   = pref("TIFFANY_esp_enable", false);
    bool aimOn   = pref("TIFFANY_aim_enable", false);
    bool droneOn = pref("TIFFANY_drone_enable", false);
    float zoom   = preff("TIFFANY_drone_zoom", 1.6f);
    float aimFov = preff("TIFFANY_aim_fov", 120.f);

    CGRect nb = [UIScreen mainScreen].nativeBounds;
    int sw = (int)nb.size.width, sh = (int)nb.size.height;
    if (sw <= 0 || sh <= 0) { sw = 1170; sh = 2532; }

    IL2Obj* cam = M_camMain ? il2_call(M_camMain, nullptr, nullptr) : nullptr;
    if (!cam && M_camAll) {
        IL2Array* a = (IL2Array*)il2_call(M_camAll, nullptr, nullptr);
        if (il2_len(a) > 0) cam = il2_at(a, 0);
    }
    IL2Obj* ctr = (cam && M_getTr) ? il2_call(M_getTr, cam, nullptr) : nullptr;
    if (ctr) {
        g_campos = bx_vec(M_getPos ? il2_call(M_getPos, ctr, nullptr) : nullptr);
        g_camrot = bx_quat(M_getRot ? il2_call(M_getRot, ctr, nullptr) : nullptr);
        float fov = bx_f(M_camGetFov ? il2_call(M_camGetFov, cam, nullptr) : nullptr, 90.f);
        if (g_baseFov <= 0) g_baseFov = fov;
        if (droneOn && M_camSetFov) {
            float f = g_baseFov * zoom;
            if (f < 40) f = 40;
            if (f > 140) f = 140;
            void* a[1] = { &f };
            il2_call(M_camSetFov, cam, a);
            g_camfov = f;
        } else {
            if (M_camSetFov && fabsf(fov - g_baseFov) > 0.5f) {
                float f = g_baseFov;
                void* a[1] = { &f };
                il2_call(M_camSetFov, cam, a);
            }
            g_camfov = g_baseFov;
        }
        g_camok = true;
    } else {
        g_camok = false;
    }

    std::vector<GHero> out;
    int n = 0;
    IL2Obj* arr = find_all(g_heroType, &n);
    g_objcount = n;
    if (n > 128) n = 128;
    for (int i = 0; i < n; ++i) {
        IL2Obj* h = il2_at((IL2Array*)arr, i);
        if (!h) continue;
        IL2Obj* tr = M_getTr ? il2_call(M_getTr, h, nullptr) : nullptr;
        if (!tr) continue;
        GVec3 f = bx_vec(M_getPos ? il2_call(M_getPos, tr, nullptr) : nullptr);
        if (f.x == 0 && f.y == 0 && f.z == 0) continue;
        GHero g;
        g.feet = f;
        g.head = GVec3{ f.x, f.y + 1.9f, f.z };
        g.hp = O_hp ? g_get<float>((uintptr_t)h + O_hp) : 100.f;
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
        GHero* best = nullptr;
        float bd = aimFov;
        for (auto& g : out) {
            if (!g.vis) continue;
            float cx = g.hx - sw * .5f, cy = g.hy - sh * .5f;
            float dd = sqrtf(cx * cx + cy * cy);
            if (dd < bd) { bd = dd; best = &g; }
        }
        if (best) {
            GQuat q;
            if (look_quat(g_campos, best->head, q) && M_setRot) {
                void* a[1] = { &q };
                il2_call(M_setRot, ctr, a);
            }
        }
    }

    g_drawn = (int)out.size();
    g_heroes = std::move(out);
}

static void gm_tick_main(void) {
    if (![NSThread isMainThread]) return;
    if ([UIApplication sharedApplication].applicationState != UIApplicationStateActive) return;
    if (g_state >= 2) { gm_frame(); return; }
    double now = CFAbsoluteTimeGetCurrent();
    if (now - g_lastBoot < 5.0) return;
    g_lastBoot = now;
    if (g_state == 0) g_t0 = now;
    boot_once();
}

// ---------------- overlay ----------------
@interface GView : UIView @end
@implementation GView
- (void)drawRect:(CGRect)rect {
    CGContextRef c = UIGraphicsGetCurrentContext();
    if (!c) return;

    // diagnostic pages
    if (!g_diag.empty()) {
        int per = 8;
        int total = (int)g_diag.size();
        int pages = (total + per - 1) / per;
        if (pages < 1) pages = 1;
        double t = CFAbsoluteTimeGetCurrent() - g_t0;
        int page = pages ? (int)((long long)(t / 3.0) % pages) : 0;
        NSMutableString* s = [NSMutableString stringWithFormat:@"[%d/%d] %s\n", page + 1, pages, g_stage.c_str()];
        for (int i = page * per; i < (page + 1) * per && i < total; ++i)
            [s appendFormat:@"%s\n", g_diag[i].c_str()];
        UIFont* f = [UIFont fontWithName:@"Menlo" size:9];
        if (!f) f = [UIFont boldSystemFontOfSize:9];
        NSDictionary* at = @{ NSFontAttributeName: f,
                              NSForegroundColorAttributeName: [UIColor colorWithRed:0.45f green:1.f blue:0.45f alpha:1.f] };
        CGSize sz = [s sizeWithAttributes:at];
        CGContextSetRGBFillColor(c, 0, 0, 0, 0.6);
        CGContextFillRect(c, CGRectMake(4, 4, sz.width + 8, sz.height + 8));
        [s drawAtPoint:CGPointMake(8, 8) withAttributes:at];
    }

    if (!pref("TIFFANY_esp_enable", false)) return;
    bool box = pref("TIFFANY_esp_box", true);
    bool nm  = pref("TIFFANY_esp_name", true);
    bool hp  = pref("TIFFANY_esp_health", true);
    bool ds  = pref("TIFFANY_esp_distance", true);
    bool ln  = pref("TIFFANY_esp_lines", true);
    CGFloat scale = [UIScreen mainScreen].nativeScale;
    for (auto& g : g_heroes) {
        if (!g.vis) continue;
        CGFloat x = g.hx / scale, y = g.hy / scale, fe = g.fy / scale;
        CGFloat h = fe - y;
        if (h < 4) continue;
        CGFloat w = h * .42f, lx = x - w * .5f;
        if (box) {
            CGContextSetLineWidth(c, 1.5);
            CGContextSetRGBStrokeColor(c, 1, 1, 1, .9);
            CGContextStrokeRect(c, CGRectMake(lx, y, w, h));
        }
        if (hp) {
            CGFloat hh = h * MIN(1.f, MAX(0.f, g.hp / 100.f));
            CGContextSetRGBFillColor(c, 0, 0, 0, .55);
            CGContextFillRect(c, CGRectMake(lx - 8, y, 3, h));
            CGContextSetRGBFillColor(c, 0, 1, 0, .95);
            CGContextFillRect(c, CGRectMake(lx - 8, y + (h - hh), 3, hh));
        }
        if (ln) {
            CGContextSetRGBStrokeColor(c, 1, 1, 1, .25);
            CGContextSetLineWidth(c, 1);
            CGContextMoveToPoint(c, rect.size.width * .5f, rect.size.height);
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
+ (instancetype)shared {
    static GLayer* s;
    static dispatch_once_t o;
    dispatch_once(&o, ^{ s = [[GLayer alloc] init]; });
    return s;
}
- (UIWindow*)findWin {
    if (@available(iOS 13.0, *)) {
        for (UIScene* sc in [UIApplication sharedApplication].connectedScenes) {
            if ([sc isKindOfClass:[UIWindowScene class]] &&
                sc.activationState == UISceneActivationStateForegroundActive) {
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
    if (!g_t0) g_t0 = CFAbsoluteTimeGetCurrent();
    UIWindow* w = [self findWin];
    if (!w) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ [self start]; });
        return;
    }
    if (self.win != w) {
        [self.view removeFromSuperview];
        self.win = w;
        self.view = [[GView alloc] initWithFrame:w.bounds];
        self.view.backgroundColor = [UIColor clearColor];
        self.view.opaque = NO;
        self.view.userInteractionEnabled = NO;
        self.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [w addSubview:self.view];
        if (!self.link) {
            self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
            [self.link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
        }
    }
    self.view.frame = self.win.bounds;
    [self.win bringSubviewToFront:self.view];
}
- (void)tick:(CADisplayLink*)l {
    gm_tick_main();
    [self.view setNeedsDisplay];
}
@end

__attribute__((constructor))
static void GLayerBoot(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [[GLayer shared] start];
        [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer* t) {
            [[GLayer shared] start];
        }];
    });
}
