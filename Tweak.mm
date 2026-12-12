#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <zlib.h>

// TIFFANY — LOCAL UI v0.4 (single file)
// Floating "T" button -> panel like the screenshot. Everything local:
// Apply only saves a choice in NSUserDefaults. No internet.

static UIColor *C(uint32_t h){return [UIColor colorWithRed:((h>>16)&255)/255.0 green:((h>>8)&255)/255.0 blue:(h&255)/255.0 alpha:1];}
static UIImage *S(NSString *n,CGFloat s){return [UIImage systemImageNamed:n withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:s weight:UIImageSymbolWeightSemibold]];}
// Skin pack hosted on GitHub (upload Skins/Alucard_Star_Wars.zip to the repo)
static NSString * const kTiffanyPackURL = @"https://raw.githubusercontent.com/sezkc16/TiffanyDyli/main/Skins/Alucard%20Star%20Wars%20by%20Toji_iOS.zip";
@interface Tiff : NSObject
@property (nonatomic,strong) UIWindow *win;
@property (nonatomic,strong) UIButton *floatBtn,*restoreBtn,*closeBtn;
@property (nonatomic,strong) UIView *panel,*side,*content,*gridBox;
@property (nonatomic,strong) UIScrollView *grid,*sideScroll;
@property (nonatomic,strong) UILabel *sub,*status;
@property (nonatomic,strong) UITextField *search;
@property (nonatomic,strong) NSArray *menu;
@property (nonatomic,strong) NSMutableArray *sideBtns;
@property (nonatomic,assign) NSInteger sec;
@property (nonatomic,strong) NSString *q;
@property (nonatomic,assign) BOOL show,installed;
@property (nonatomic,strong) UITextField *licenseField;
@property (nonatomic,strong) UILabel *licenseStatus;
// method declarations (silences -Wobjc-method-access, needed when a
// method is messagesent before its definition further down the file)
- (void)rotated; - (UIWindow*)findWin; - (void)install; - (void)tryInstall:(NSInteger)n;
- (void)makeFloat; - (void)dragFloat:(UIPanGestureRecognizer*)g; - (void)tapFloat;
- (CGFloat)sideW; - (void)layout; - (void)makePanel; - (void)makeSide;
- (void)sideStyles; - (void)sideTap:(UIButton*)b; - (void)close; - (void)showPanelBy:(BOOL)show;
- (void)toast:(NSString*)text; - (NSString*)title; - (NSString*)heroName;
- (NSString*)key:(NSString*)skin; - (void)build;
- (void)searchChanged:(UITextField*)f; - (void)fillGrid;
- (void)applyTap:(UIButton*)b; - (void)restoreAll;
- (BOOL)isImportSection; - (NSString*)importFolder; - (NSArray*)importedFiles;
- (void)fillImported;
- (UIView*)importCard:(NSString*)file w:(CGFloat)w h:(CGFloat)h idx:(NSInteger)idx;
- (void)buildSettingsInContent:(UIView*)content width:(CGFloat)cw height:(CGFloat)ch;
- (UIView*)settingsSwitchRowY:(CGFloat)y width:(CGFloat)cw title:(NSString*)title subtitle:(NSString*)subtitle on:(BOOL)on action:(SEL)sel;
- (void)streamerToggled:(UISwitch*)sw; - (void)hapticsToggled:(UISwitch*)sw;
- (void)opacityChanged:(UISlider*)sl; - (void)activateLicenseTapped:(UIButton*)btn;
- (void)threeFingerTapped:(UITapGestureRecognizer*)g;
- (void)buildESPInContent:(UIView*)content width:(CGFloat)cw height:(CGFloat)ch;
- (void)buildAimInContent:(UIView*)content width:(CGFloat)cw height:(CGFloat)ch;
- (void)espToggled:(UISwitch*)sw; - (void)aimToggled:(UISwitch*)sw;
- (void)aimFovChanged:(UISlider*)sl; - (void)aimSmoothChanged:(UISlider*)sl;
- (void)aimPartChanged:(UISegmentedControl*)sc;
- (void)buildDroneInContent:(UIView*)content width:(CGFloat)cw height:(CGFloat)ch;
- (void)droneToggled:(UISwitch*)sw; - (void)droneZoomChanged:(UISlider*)sl; - (void)droneFovChanged:(UISlider*)sl;
- (UIView*)makePackCardWithWidth:(CGFloat)w height:(CGFloat)h;
- (void)packApplyTapped:(UIButton*)btn;
- (void)downloadAndApplyPack; - (void)applyExtractedPack:(NSString*)extractDir;
- (BOOL)extractPackAtPath:(NSString*)zipPath toFolder:(NSString*)destDir error:(NSString**)outErr;
- (NSString*)packRelativePath:(NSString*)name;
- (NSString*)findGameAssetsRoot;
- (void)replacePackFilesFromDir:(NSString*)packDir gameRoot:(NSString*)root;
- (void)restorePackFiles;
@end

@implementation Tiff
+ (instancetype)shared{static Tiff *t;static dispatch_once_t o;dispatch_once(&o,^{t=[[self alloc]init];});return t;}
- (instancetype)init{
  self=[super init];
  if(self){
    _sec=0;_q=@"";
    _menu=@[@"Skins",@"Recall Effects",@"Drone View",@"Elimination",@"ESP",@"Aim Assist",@"Settings"];
    _sideBtns=[NSMutableArray array];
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
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
  return [UIApplication sharedApplication].windows.firstObject;
#pragma clang diagnostic pop
}
- (void)install{if(self.installed)return;self.installed=YES;[self tryInstall:0];}
- (void)tryInstall:(NSInteger)n{
  UIWindow *w=[self findWin];
  if(!w){if(n<30){dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(0.5*NSEC_PER_SEC)),dispatch_get_main_queue(),^{ [self tryInstall:n+1]; });}return;}
  self.win=w;[self makeFloat];[self makePanel];
  NSLog(@"[TIFFANY] UI installed");
}
- (void)makeFloat{
  UIButton *b=[UIButton buttonWithType:UIButtonTypeCustom];
  b.frame=CGRectMake(14,100,50,50);b.layer.cornerRadius=25;
  b.backgroundColor=[C(0x10231A)colorWithAlphaComponent:0.92];
  b.layer.borderWidth=1.5;b.layer.borderColor=C(0x2EE66B).CGColor;
  b.layer.shadowColor=UIColor.blackColor.CGColor;b.layer.shadowOpacity=0.35;b.layer.shadowRadius=8;
  [b setTitle:@"T" forState:UIControlStateNormal];
  [b setTitleColor:C(0x2EE66B) forState:UIControlStateNormal];
  b.titleLabel.font=[UIFont systemFontOfSize:23 weight:UIFontWeightBlack];
  [b addTarget:self action:@selector(tapFloat) forControlEvents:UIControlEventTouchUpInside];
  [b addGestureRecognizer:[[UIPanGestureRecognizer alloc]initWithTarget:self action:@selector(dragFloat:)]];
  self.floatBtn=b;
  b.hidden=[[NSUserDefaults standardUserDefaults]boolForKey:@"TIFFANY_streamer"];
  [self.win addSubview:b];
  UITapGestureRecognizer *tg=[[UITapGestureRecognizer alloc]initWithTarget:self action:@selector(threeFingerTapped:)];
  tg.numberOfTouchesRequired=3;tg.numberOfTapsRequired=2;tg.cancelsTouchesInView=NO;
  [self.win addGestureRecognizer:tg];
}
- (void)threeFingerTapped:(UITapGestureRecognizer*)g{
  if(g.state!=UIGestureRecognizerStateRecognized) return;
  BOOL streamer=[[NSUserDefaults standardUserDefaults]boolForKey:@"TIFFANY_streamer"];
  if(streamer){
    self.floatBtn.hidden=!self.floatBtn.hidden;
    [self.win bringSubviewToFront:self.floatBtn];
    NSLog(@"[TIFFANY] Streamer mode: icon %@", self.floatBtn.hidden?@"hidden":@"shown");
  }else{
    [self showPanelBy:!self.show];
  }
}
- (void)dragFloat:(UIPanGestureRecognizer*)g{
  UIView *w=self.floatBtn.superview;CGPoint t=[g translationInView:w];
  CGRect f=self.floatBtn.frame;f.origin.x+=t.x;f.origin.y+=t.y;
  f.origin.x=MAX(4,MIN(f.origin.x,w.bounds.size.width-f.size.width-4));
  f.origin.y=MAX(4,MIN(f.origin.y,w.bounds.size.height-f.size.height-4));
  self.floatBtn.frame=f;CGPoint z=t;z.x=0;z.y=0;[g setTranslation:z inView:w];
}
- (void)tapFloat{[self showPanelBy:!self.show];}
- (CGFloat)sideW{return self.panel.bounds.size.width>=700?200:150;}
- (void)layout{
  if(!self.panel) return;
  CGFloat sw = self.win.bounds.size.width;
  CGFloat sh = self.win.bounds.size.height;
  CGFloat pw = MIN(sw * 0.82, 780);
  CGFloat ph = MIN(sh * 0.78, 500);
  if(pw < 300) pw = sw - 16;
  if(ph < 280) ph = sh - 16;
  CGFloat sideW = [self sideW];
  self.panel.frame = CGRectMake((sw - pw) / 2, (sh - ph) / 2, pw, ph);
  self.side.frame = CGRectMake(0, 0, sideW, ph);
  self.content.frame = CGRectMake(sideW, 0, pw - sideW, ph);
  self.closeBtn.frame = CGRectMake(pw - 48, 10, 36, 36);
  self.restoreBtn.frame = CGRectMake(10, ph - 52, sideW - 20, 38);
  if(self.sideScroll){
    self.sideScroll.frame = CGRectMake(0, 86, sideW, MAX(0, ph - 86 - 62));
    self.sideScroll.contentSize = CGSizeMake(sideW, self.menu.count * 44 + 12);
  }
  for(UIButton *b in self.sideBtns){
    b.frame = CGRectMake(10, b.frame.origin.y, sideW - 20, 36);
  }
}
- (void)makePanel{
  UIView *p=[[UIView alloc]init];
  p.backgroundColor=C(0x0B0B0D);p.layer.cornerRadius=20;p.layer.masksToBounds=YES;
  p.layer.borderWidth=1;p.layer.borderColor=C(0x26262A).CGColor;
  p.layer.shadowColor=UIColor.blackColor.CGColor;p.layer.shadowOpacity=0.45;p.layer.shadowRadius=24;
  p.hidden=YES;self.panel=p;[self.win addSubview:p];
  [self makeSide];
  self.content=[[UIView alloc]init];self.content.backgroundColor=C(0x0B0B0D);[p addSubview:self.content];
  UIButton *x=[UIButton buttonWithType:UIButtonTypeCustom];
  x.backgroundColor=C(0x1C1C1F);x.layer.cornerRadius=10;x.layer.masksToBounds=YES;
  [x setImage:S(@"xmark",15) forState:UIControlStateNormal];x.tintColor=UIColor.whiteColor;
  [x addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
  self.closeBtn=x;[p addSubview:x];
  UILabel *st=[[UILabel alloc]init];
  st.backgroundColor=[C(0x14532D)colorWithAlphaComponent:0.95];st.textColor=UIColor.whiteColor;
  st.font=[UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];st.textAlignment=NSTextAlignmentCenter;
  st.layer.cornerRadius=12;st.layer.masksToBounds=YES;st.alpha=0;st.userInteractionEnabled=NO;
  self.status=st;[p addSubview:st];
  [self layout];
}
- (void)makeSide{
  UIView *s=[[UIView alloc]init];s.backgroundColor=C(0x0B0B0D);self.side=s;[self.panel addSubview:s];
  UILabel *t=[[UILabel alloc]initWithFrame:CGRectMake(16,14,150,24)];
  t.text=@"TIFFANY";t.textColor=UIColor.whiteColor;t.font=[UIFont systemFontOfSize:18 weight:UIFontWeightBlack];[s addSubview:t];
  UILabel *v=[[UILabel alloc]initWithFrame:CGRectMake(16,40,150,14)];
  v.text=@"LOCAL UI • v0.4";v.textColor=C(0x8E8E93);v.font=[UIFont systemFontOfSize:10 weight:UIFontWeightMedium];[s addSubview:v];
  UIView *dot=[[UIView alloc]initWithFrame:CGRectMake(16,62,8,8)];
  dot.backgroundColor=C(0x2EE66B);dot.layer.cornerRadius=4;[s addSubview:dot];
  UILabel *on=[[UILabel alloc]initWithFrame:CGRectMake(30,58,150,16)];
  on.text=@"Offline preview";on.textColor=C(0x2EE66B);on.font=[UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];[s addSubview:on];
  UIScrollView *ss=[[UIScrollView alloc]initWithFrame:CGRectMake(0,86,200,300)];
  ss.showsVerticalScrollIndicator=NO;[s addSubview:ss];self.sideScroll=ss;
  CGFloat y=6;
  for(NSInteger i=0;i<(NSInteger)self.menu.count;i++){
    UIButton *b=[UIButton buttonWithType:UIButtonTypeCustom];
    b.frame=CGRectMake(10,y,180,36);b.tag=i;b.layer.cornerRadius=9;b.layer.masksToBounds=YES;
    b.contentHorizontalAlignment=UIControlContentHorizontalAlignmentLeft;b.titleEdgeInsets=UIEdgeInsetsMake(0,12,0,0);
    [b setTitle:self.menu[i] forState:UIControlStateNormal];
    b.titleLabel.font=[UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    [b addTarget:self action:@selector(sideTap:) forControlEvents:UIControlEventTouchUpInside];
    [ss addSubview:b];[self.sideBtns addObject:b];y+=44;
  }
  ss.contentSize=CGSizeMake(200,self.menu.count*44+12);
