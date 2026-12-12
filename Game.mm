#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <mach/mach.h>
#include <cmath>
#include <string>
#include <vector>
#include <mutex>

typedef struct { float x,y,z; } GVec3;
typedef struct { float x,y,z,w; } GQuat;

static bool g_rd(uintptr_t a, void* o, size_t n){
  if(!a||!n) return false;
  vm_size_t got=0;
  return vm_read_overwrite(mach_task_self(),(vm_address_t)a,(mach_vm_size_t)n,(mach_vm_address_t)o,&got)==KERN_SUCCESS && got==n;
}
template<typename T> static T g_get(uintptr_t a){ T v{}; g_rd(a,&v,sizeof(T)); return v; }
static bool g_wr(uintptr_t a,const void* in,size_t n){
  if(!a||!n) return false;
  return vm_write(mach_task_self(),(vm_address_t)a,(vm_offset_t)in,(mach_msg_type_number_t)n)==KERN_SUCCESS;
}

// ---------- il2cpp ----------
typedef void IL2Domain; typedef void IL2Image; typedef void IL2Class; typedef void IL2Obj;
typedef void IL2Type; typedef void IL2Method; typedef void IL2Field; typedef void IL2Array;

typedef IL2Domain*(*f_dom)(void);
typedef const void**(*f_asm)(IL2Domain*,size_t*);
typedef IL2Image*(*f_img)(const void*);
typedef const char*(*f_imgname)(IL2Image*);
typedef IL2Class*(*f_cls)(IL2Image*,const char*,const char*);
typedef const char*(*f_clsname)(IL2Class*);
typedef IL2Class*(*f_objcls)(IL2Obj*);
typedef IL2Field*(*f_field)(IL2Class*,const char*);
typedef size_t(*f_foff)(IL2Field*);
typedef IL2Type*(*f_ctype)(IL2Class*);
typedef IL2Obj*(*f_tobj)(IL2Type*);
typedef IL2Method*(*f_meth)(IL2Class*,const char*,int);
typedef IL2Obj*(*f_invoke)(const IL2Method*,void*,void**,IL2Obj**);
typedef IL2Domain*(*f_attach)(IL2Domain*);

static f_dom P_dom; static f_asm P_asm; static f_img P_img; static f_imgname P_imgname;
static f_cls P_cls; static f_clsname P_clsname; static f_objcls P_objcls;
static f_field P_field; static f_foff P_foff; static f_ctype P_ctype; static f_tobj P_tobj;
static f_meth P_meth; static f_invoke P_invoke; static f_attach P_attach;
static IL2Domain* g_domain=nullptr;

#define LD(f,n) f=(decltype(f))dlsym(RTLD_DEFAULT,n)

static bool il2_load(void){
  LD(P_dom,"il2cpp_domain_get"); LD(P_asm,"il2cpp_domain_get_assemblies");
  LD(P_img,"il2cpp_assembly_get_image"); LD(P_imgname,"il2cpp_image_get_name");
  LD(P_cls,"il2cpp_class_from_name"); LD(P_clsname,"il2cpp_class_get_name");
  LD(P_objcls,"il2cpp_object_get_class"); LD(P_field,"il2cpp_class_get_field_from_name");
  LD(P_foff,"il2cpp_field_get_offset"); LD(P_ctype,"il2cpp_class_get_type");
  LD(P_tobj,"il2cpp_type_get_object"); LD(P_meth,"il2cpp_class_get_method_from_name");
  LD(P_invoke,"il2cpp_runtime_invoke"); LD(P_attach,"il2cpp_thread_attach");
  if(!P_dom||!P_asm||!P_cls||!P_meth||!P_invoke) return false;
  g_domain=P_dom();
  if(g_domain&&P_attach) P_attach(g_domain);
  return g_domain!=nullptr;
}
static IL2Image* il2_image(const char* name){
  size_t n=0; const void** a=P_asm(g_domain,&n); if(!a) return nullptr;
  size_t nl=strlen(name);
  for(size_t i=0;i<n;i++){
    IL2Image* im=P_img(a[i]); if(!im) continue;
    const char* nm=P_imgname(im); if(!nm) continue;
    size_t ml=strlen(nm);
    if(!strcmp(nm,name)) return im;
    if(ml>nl&&!strcmp(nm+ml-nl,name)) return im;
  }
  return nullptr;
}
static IL2Obj* il2_call(IL2Method* m,void* obj,void** p){
  if(!m) return nullptr; IL2Obj* e=nullptr; IL2Obj* r=P_invoke(m,obj,p,&e); return e?nullptr:r;
}
static int il2_len(IL2Array* a){ return a?(int)g_get<int32_t>((uintptr_t)a+0x18):0; }
static IL2Obj* il2_at(IL2Array* a,int i){ return a?(IL2Obj*)g_get<uintptr_t>((uintptr_t)a+0x20+8*(uintptr_t)i):nullptr; }

// ---------- game ----------
static IL2Class* g_hero=nullptr; static IL2Method* g_find=nullptr; static IL2Obj* g_typeObj=nullptr;
static IL2Class* K_obj=nullptr,*K_comp=nullptr,*K_tr=nullptr,*K_cam=nullptr;
static IL2Method* M_getTr=nullptr,*M_getPos=nullptr,*M_setPos=nullptr,*M_getRot=nullptr,*M_setRot=nullptr;
static IL2Method* M_camMain=nullptr,*M_camGetFov=nullptr,*M_camSetFov=nullptr;
static size_t O_team=0,O_hp=0,O_maxhp=0,O_name=0;
static bool g_fields=false;

struct GHero{ GVec3 feet,head; float hp,dist; std::string name; int team; bool vis; float hx,hy,fx,fy; };
static std::mutex g_mtx;
static std::vector<GHero> g_heroes;
static GVec3 g_campos; static GQuat g_camrot; static float g_camfov=90; static bool g_camok=false;
static bool g_ready=false;

static size_t find_off(IL2Class* k,const char* const* names,int n){
  for(int i=0;i<n;i++){ IL2Field* f=P_field(k,names[i]); if(f) return P_foff(f); }
  return 0;
}

static II2Obj* g_dummy; // placeholder removed below
