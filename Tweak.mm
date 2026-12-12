#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

// TIFFANY — LOCAL UI v0.3 (single file)
// Floating "T" button -> panel like the screenshot. Everything local:
// Apply only saves a choice in NSUserDefaults. No internet.

static UIColor *C(uint32_t h){return [UIColor colorWithRed:((h>>16)&255)/255.0 green:((h>>8)&255)/255.0 blue:(h&255)/255.0 alpha:1];}
static UIImage *S(NSString *n,CGFloat s){return [UIImage systemImageNamed:n withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:s weight:UIImageSymbolWeightSemibold]];}
static NSDictionary *SK(NSString *n,NSString *i,uint32_t a,uint32_t b){return @{@"n":n,@"i":i,@"a":@(a),@"b":@(b)};}
static NSDictionary *HR(NSString *n,NSArray *s){return @{@"n":n,@"s":s};}

@interface Tiff : NSObject
@property (nonatomic,strong) UIWindow *win;
@property (nonatomic,strong) UIButton *floatBtn,*restoreBtn,*closeBtn;
@property (nonatomic,strong) UIView *panel,*side,*content,*gridBox;
@property (nonatomic,strong) UIScrollView *grid,*chips;
@property (nonatomic,strong) UILabel *sub,*status;
@property (nonatomic,strong) UITextField *search;
@property (nonatomic,strong) NSArray *menu,*heroes;
@property (nonatomic,strong) NSMutableArray *sideBtns;
@property (nonatomic,assign) NSInteger sec,hero;
@property (nonatomic,strong) NSString *q;
@property (nonatomic,assign) BOOL show,installed;
@end

@implementation Tiff
+ (instancetype)shared{static Tiff *t;static dispatch_once_t o;dispatch_once(&o,^{t=[[self alloc]init];});return t;}
- (instancetype)init{
  self=[super init];
  if(self){
    _sec=0;_hero=1;_q=@"";
    _menu=@[@"Skins",@"Recall Effects",@"Drone View",@"Spawn Effects",@"Elimination",@"Trails",@"Settings",@"Account"];
    _sideBtns=[NSMutableArray array];
    _heroes=@[
      HR(@"Hayabusa",@[SK(@"Shadow Fang",@"moon.fill",0x0B1D3A,0x12315E),SK(@"Phoenix",@"flame.fill",0x5C2E08,0x8A4B12),SK(@"Oni.master",@"sparkles",0x2A0E35,0x471A5E)]),
      HR(@"Gusion",@[SK(@"Emerald",@"sparkles",0x064E3B,0x065F46),SK(@"Solar",@"sun.max.fill",0x7C4A03,0xA16207),SK(@"Crimson",@"flame.fill",0x6D0F1A,0x8F1626)]),
      HR(@"Argus",@[SK(@"Celestial",@"star.fill",0x1E2A52,0x2E4373),SK(@"Void",@"moon.fill",0x14141C,0x262633),SK(@"Crimson",@"flame.fill",0x6D0F1A,0x8F1626)]),
      HR(@"Alpha",@[SK(@"Prototype",@"gearshape.fill",0x22303C,0x354A5C),SK(@"Solar",@"sun.max.fill",0x7C4A03,0xA16207),SK(@"Void",@"hexagon.fill",0x14141C,0x262633)]),
      HR(@"Ling",@[SK(@"Tempest",@"bolt.fill",0x0B2E4A,0x14507E),SK(@"Jade",@"leaf.fill",0x064E3B,0x065F46),SK(@"Solar",@"sun.max.fill",0x7C4A03,0xA16207)]),
      HR(@"Lancelot",@[SK(@"Emerald",@"leaf.fill",0x064E3B,0x065F46),SK(@"Crimson",@"flame.fill",0x6D0F1A,0x8F1626),SK(@"Solar",@"sun.max.fill",0x7C4A03,0xA16207)]),
      HR(@"Granger",@[SK(@"Shadow",@"moon.fill",0x1B1B24,0x2E2E3E),SK(@"Solar",@"sun.max.fill",0x7C4A03,0xA16207),SK(@"Crimson",@"flame.fill",0x6D0F1A,0x8F1626)]),
      HR(@"Esmeralda",@[SK(@"Starlight",@"star.fill",0x2A0E35,0x471A5E),SK(@"Emerald",@"sparkles",0x064E3B,0x065F46),SK(@"Crimson",@"flame.fill",0x6D0F1A,0x8F1626)]),
    ];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(rotated) name:UIDeviceOrientationDidChangeNotification object:nil];
  }
  return self;
}
- (void)rotated{if(self.panel&&!self.panel.hidden){[self layout];[self build];}}
- (UIWindow*)findWin{
  if(@available(iOS 13.0,*)){
    for(UIScene *sc in [UIApplication sharedApplication].connectedScenes){
      if([sc isKindOfClass:[UIWindowScene class]]&&sc.activationState==UISceneActivationStateForegroundActive){
        UIWindowScene *ws=(UIWindowScene*)sc;
        for(UIWindow *w in ws.windows)if(w.isKeyWindow)return w;
        return ws.windows.firstObject;
      }
    }
  }
  return [UIApplication sharedApplication].windows.firstObject;
}
- (void)install{if(self.installed)return;self.installed=YES;[self tryInstall:0];}
- (void)tryInstall:(NSInteger)n{
  UIWindow *w=[self findWin];
  if(!w){if(n<30){__weak typeof(self) s=self;dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(0.5*NSEC_PER_SEC)),dispatch_get_main_queue(),^{ [s tryInstall:n+1]; });}return;}
  self.win=w;[self makeFloat];[self makePanel];
  NSLog(@"[TIFFANY] UI installed");
}
- (void)makeFloat{
  UIButton *b=[UIButton buttonWithType:UIButtonTypeCustom];
  b.frame=CGRectMake(18,120,56,56);b.layer.cornerRadius=28;
  b.backgroundColor=[C(0x10231A)colorWithAlphaComponent:0.92];
  b.layer.borderWidth=1.5;b.layer.borderColor=C(0x2EE66B).CGColor;
  b.layer.shadowColor=UIColor.blackColor.CGColor;b.layer.shadowOpacity=0.35;b.layer.shadowRadius=8;
  [b setTitle:@"T" forState:UIControlStateNormal];
  [b setTitleColor:C(0x2EE66B) forState:UIControlStateNormal];
  b.titleLabel.font=[UIFont systemFontOfSize:26 weight:UIFontWeightBlack];
  [b addTarget:self action:@selector(tapFloat) forControlEvents:UIControlEventTouchUpInside];
  [b addGestureRecognizer:[[UIPanGestureRecognizer alloc]initWithTarget:self action:@selector(dragFloat:)]];
  self.floatBtn=b;[self.win addSubview:b];
}
- (void)dragFloat:(UIPanGestureRecognizer*)g{
  UIView *w=self.floatBtn.superview;CGPoint t=[g translationInView:w];
  CGRect f=self.floatBtn.frame;f.origin.x+=t.x;f.origin.y+=t.y;
  f.origin.x=MAX(4,MIN(f.origin.x,w.bounds.size.width-f.size.width-4));
  f.origin.y=MAX(4,MIN(f.origin.y,w.bounds.size.height-f.size.height-4));
  self.floatBtn.frame=f;[g setTranslation:CGPointZero inView:w];
}
- (void)tapFloat{[self setPanel:!self.show];}
- (CGFloat)sideW{return self.panel.bounds.size.width>=700?215:165;}
- (void)layout{
  if(!self.panel)return;
  CGFloat sw=self.win.bounds.size.width,sh=self.win.bounds.size.height;
  CGFloat pw=MIN(sw-16,940),ph=MIN(sh-16,620);if(ph<420)ph=sh-16;
  self.panel.frame=CGRectMake((sw-pw)/2,(sh-ph)/2,pw,ph);
  self.side.frame=CGRectMake(0,0,[self sideW],ph);
  self.content.frame=CGRectMake([self sideW],0,pw-[self sideW],ph);
  self.closeBtn.frame=CGRectMake(pw-52,12,40,40);
  self.restoreBtn.frame=CGRectMake(12,ph-60,[self sideW]-24,44);
