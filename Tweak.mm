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
@property (nonatomic,strong) UIScrollView *grid,*chips,*sideScroll;
@property (nonatomic,strong) UILabel *sub,*status;
@property (nonatomic,strong) UITextField *search;
@property (nonatomic,strong) NSArray *menu,*heroes;
@property (nonatomic,strong) NSMutableArray *sideBtns;
@property (nonatomic,assign) NSInteger sec,hero;
@property (nonatomic,strong) NSString *q;
@property (nonatomic,assign) BOOL show,installed;
// method declarations (silences -Wobjc-method-access, needed when a
// method is messagesent before its definition further down the file)
- (void)rotated; - (UIWindow*)findWin; - (void)install; - (void)tryInstall:(NSInteger)n;
- (void)makeFloat; - (void)dragFloat:(UIPanGestureRecognizer*)g; - (void)tapFloat;
- (CGFloat)sideW; - (void)layout; - (void)makePanel; - (void)makeSide;
- (void)sideStyles; - (void)sideTap:(UIButton*)b; - (void)close; - (void)showPanelBy:(BOOL)show;
- (void)toast:(NSString*)text; - (NSString*)title; - (NSArray*)skins; - (NSString*)heroName;
- (NSString*)key:(NSString*)skin; - (void)build; - (void)chipTap:(UIButton*)b;
- (void)searchChanged:(UITextField*)f; - (void)fillGrid;
- (UIView*)card:(NSDictionary*)skin w:(CGFloat)w h:(CGFloat)h idx:(NSInteger)idx;
- (void)applyTap:(UIButton*)b; - (void)restoreAll;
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
  self.floatBtn=b;[self.win addSubview:b];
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
  v.text=@"LOCAL UI • v0.3";v.textColor=C(0x8E8E93);v.font=[UIFont systemFontOfSize:10 weight:UIFontWeightMedium];[s addSubview:v];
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
  UIButton *r=[UIButton buttonWithType:UIButtonTypeCustom];
  r.backgroundColor=[C(0x3B1114)colorWithAlphaComponent:0.55];r.layer.cornerRadius=10;
  r.layer.borderWidth=1.5;r.layer.borderColor=C(0xFF4D4D).CGColor;
  [r setTitle:@"Restore All" forState:UIControlStateNormal];
  [r setTitleColor:C(0xFF6B6B) forState:UIControlStateNormal];
  r.titleLabel.font=[UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
  [r addTarget:self action:@selector(restoreAll) forControlEvents:UIControlEventTouchUpInside];
  self.restoreBtn=r;[s addSubview:r];
  [self sideStyles];
}
- (void)sideStyles{
  for(NSInteger i=0;i<(NSInteger)self.sideBtns.count;i++){
    UIButton *b=self.sideBtns[i];BOOL sel=(i==self.sec);
    b.backgroundColor=sel?C(0x3A2F10):[UIColor clearColor];
    [b setTitleColor:sel?C(0xFFD84D):C(0xE5E5EA) forState:UIControlStateNormal];
  }
}
- (void)sideTap:(UIButton*)b{self.sec=b.tag;self.q=@"";[self sideStyles];[self build];}
- (void)close{[self showPanelBy:NO];}
- (void)showPanelBy:(BOOL)show{
  if(!self.panel){[self makePanel];if(!self.panel)return;}
  self.show=show;self.panel.hidden=!show;
  if(show){[self layout];[self build];[self.win bringSubviewToFront:self.panel];[self.win bringSubviewToFront:self.floatBtn];}
}
- (void)toast:(NSString*)text{
  CGFloat pw=self.panel.bounds.size.width,ph=self.panel.bounds.size.height;
  self.status.text=text;self.status.frame=CGRectMake(pw/2-190,ph-58,380,38);
  [self.panel bringSubviewToFront:self.status];
  [UIView animateWithDuration:0.15 animations:^{self.status.alpha=1;}];
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(2.0*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
    [UIView animateWithDuration:0.25 animations:^{self.status.alpha=0;}];
  });
}
- (NSString*)title{
  return @[@"Hero Skins",@"Recall Effects",@"Drone View",@"Spawn Effects",@"Elimination Effects",@"Trail Effects",@"Settings",@"Account"][self.sec];
}
- (NSArray*)skins{
  if(self.sec==0)return self.heroes[self.hero][@"s"];
  if(self.sec==2)return @[SK(@"1.5x Distance",@"arrow.up.left.arrow.down.right",0x0B2E4A,0x14507E),SK(@"2.0x Distance",@"arrow.up.left.arrow.down.right",0x064E3B,0x065F46),SK(@"2.5x Distance",@"arrow.up.left.arrow.down.right",0x7C4A03,0xA16207),SK(@"3.0x Distance",@"arrow.up.left.arrow.down.right",0x6D0F1A,0x8F1626)];
  if(self.sec==6)return @[SK(@"Opacity 100%",@"circlebadge.fill",0x22303C,0x354A5C),SK(@"Opacity 90%",@"circlebadge.fill",0x0B2E4A,0x14507E),SK(@"Opacity 80%",@"circlebadge.fill",0x14141C,0x262633),SK(@"Haptics On",@"iphone.radiowaves.left.and.right",0x064E3B,0x065F46)];
  if(self.sec==7)return @[SK(@"Guest (Local)",@"person.fill",0x064E3B,0x065F46),SK(@"Local UI v0.3",@"sparkles",0x2A0E35,0x471A5E),SK(@"Offline Preview",@"wifi.slash",0x22303C,0x354A5C)];
  NSString *sfx=@{@(1):@"Recall",@(3):@"Spawn",@(4):@"Elimination",@(5):@"Trail"}[@(self.sec)];
  NSString *ic=@{@(1):@"arrow.counterclockwise",@(3):@"bolt.fill",@(4):@"xmark.octagon.fill",@(5):@"wind"}[@(self.sec)];
  return @[
    SK([NSString stringWithFormat:@"Emerald %@",sfx],ic,0x064E3B,0x065F46),
    SK([NSString stringWithFormat:@"Solar %@",sfx],@"sun.max.fill",0x7C4A03,0xA16207),
    SK([NSString stringWithFormat:@"Crimson %@",sfx],@"flame.fill",0x6D0F1A,0x8F1626),
    SK([NSString stringWithFormat:@"Void %@",sfx],@"moon.fill",0x14141C,0x262633)];
}
- (NSString*)heroName{return self.sec==0?self.heroes[self.hero][@"n"]:self.menu[self.sec];}
- (NSString*)key:(NSString*)skin{return [NSString stringWithFormat:@"TIFFANY_%ld_%@_%@",(long)self.sec,[self heroName],skin];}
- (void)build{
  for(UIView *v in [NSArray arrayWithArray:self.content.subviews])[v removeFromSuperview];
  self.chips=nil;self.grid=nil;self.gridBox=nil;self.search=nil;self.sub=nil;
  CGFloat cw=self.content.bounds.size.width,ch=self.content.bounds.size.height;
  if(cw<=0){cw=self.panel.bounds.size.width-[self sideW];ch=self.panel.bounds.size.height;}
  UILabel *t=[[UILabel alloc]initWithFrame:CGRectMake(18,10,cw-80,24)];
  t.text=[self title];t.textColor=UIColor.whiteColor;t.font=[UIFont systemFontOfSize:19 weight:UIFontWeightBold];
  [self.content addSubview:t];
  UIView *box=[[UIView alloc]initWithFrame:CGRectMake(18,42,cw-36,38)];
  box.backgroundColor=C(0x1C1C1F);box.layer.cornerRadius=19;box.layer.masksToBounds=YES;[self.content addSubview:box];
  UIImageView *mag=[[UIImageView alloc]initWithImage:S(@"magnifyingglass",14)];
  mag.tintColor=C(0x98989F);mag.frame=CGRectMake(14,11,16,16);[box addSubview:mag];
  UITextField *f=[[UITextField alloc]initWithFrame:CGRectMake(38,2,cw-90,32)];
  f.text=self.q;f.textColor=UIColor.whiteColor;f.font=[UIFont systemFontOfSize:15];f.tintColor=C(0x2EE66B);
  f.clearButtonMode=UITextFieldViewModeWhileEditing;
  f.attributedPlaceholder=[[NSAttributedString alloc]initWithString:@"Search hero or skin..." attributes:@{NSForegroundColorAttributeName:C(0x98989F)}];
  [f addTarget:self action:@selector(searchChanged:) forControlEvents:UIControlEventEditingChanged];
  [box addSubview:f];self.search=f;
  CGFloat gridY=108;
  if(self.sec==0){
    UIScrollView *cs=[[UIScrollView alloc]initWithFrame:CGRectMake(18,86,cw-36,34)];
    cs.showsHorizontalScrollIndicator=NO;[self.content addSubview:cs];self.chips=cs;
    CGFloat x=0;
    for(NSInteger i=0;i<(NSInteger)self.heroes.count;i++){
      NSString *n=self.heroes[i][@"n"];
      CGSize ts=[n sizeWithAttributes:@{NSFontAttributeName:[UIFont systemFontOfSize:14 weight:UIFontWeightSemibold]}];
      CGFloat w=ts.width+30;
      UIButton *c=[UIButton buttonWithType:UIButtonTypeCustom];
      c.frame=CGRectMake(x,1,w,30);c.tag=i;c.layer.cornerRadius=9;c.layer.masksToBounds=YES;
      [c setTitle:n forState:UIControlStateNormal];
      c.titleLabel.font=[UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
      BOOL sel=(i==self.hero);
      c.backgroundColor=sel?C(0x1E3A24):C(0x1C1C1F);
      [c setTitleColor:sel?C(0x2EE66B):UIColor.whiteColor forState:UIControlStateNormal];
      [c addTarget:self action:@selector(chipTap:) forControlEvents:UIControlEventTouchUpInside];
      [cs addSubview:c];x+=w+8;
    }
    cs.contentSize=CGSizeMake(MAX(x,cw-36),34);
    gridY=144;
  }
  UILabel *sub=[[UILabel alloc]initWithFrame:CGRectMake(18,gridY-22,cw-36,18)];
  sub.textColor=C(0xA1A1AA);sub.font=[UIFont systemFontOfSize:12];[self.content addSubview:sub];self.sub=sub;
  UIScrollView *gs=[[UIScrollView alloc]initWithFrame:CGRectMake(0,gridY,cw,ch-gridY-10)];
  gs.showsVerticalScrollIndicator=NO;[self.content addSubview:gs];self.grid=gs;
  self.gridBox=[[UIView alloc]initWithFrame:CGRectMake(0,0,cw,ch)];[gs addSubview:self.gridBox];
  [self fillGrid];
}
- (void)chipTap:(UIButton*)b{self.hero=b.tag;[self build];}
- (void)searchChanged:(UITextField*)f{
  self.q=f.text?:@"";
  if(self.sec==0&&self.q.length){
    NSString *nd=[self.q lowercaseString];
    for(NSInteger i=0;i<(NSInteger)self.heroes.count;i++){
      BOOL hit=[[self.heroes[i][@"n"] lowercaseString]containsString:nd];
      if(!hit)for(NSDictionary *s in self.heroes[i][@"s"])if([[s[@"n"] lowercaseString]containsString:nd]){hit=YES;break;}
      if(hit&&i!=self.hero){self.hero=i;break;}
    }
    for(UIView *v in self.chips.subviews)if([v isKindOfClass:[UIButton class]]){
      UIButton *c=(UIButton*)v;BOOL sel=(c.tag==self.hero);
      c.backgroundColor=sel?C(0x1E3A24):C(0x1C1C1F);
      [c setTitleColor:sel?C(0x2EE66B):UIColor.whiteColor forState:UIControlStateNormal];
    }
  }
  [self fillGrid];
}
- (void)fillGrid{
  if(!self.gridBox)return;
  for(UIView *v in [NSArray arrayWithArray:self.gridBox.subviews])[v removeFromSuperview];
  NSMutableArray *list=[NSMutableArray array];
  for(NSDictionary *s in [self skins])
    if(!self.q.length||[[s[@"n"] lowercaseString]containsString:[self.q lowercaseString]])[list addObject:s];
  self.sub.text=self.sec==0?[NSString stringWithFormat:@"%@ · %lu demo previews",[self heroName],(unsigned long)list.count]
                            :[NSString stringWithFormat:@"%@ · local previews",self.menu[self.sec]];
  CGFloat cw=self.gridBox.bounds.size.width;if(cw<=0)cw=self.content.bounds.size.width;if(cw<=0)cw=500;
  NSInteger cols=cw>=520?3:2;CGFloat pad=12,cardW=(cw-pad*(cols+1))/cols,cardH=176;
  if(!list.count){
    UILabel *e=[[UILabel alloc]initWithFrame:CGRectMake(20,40,cw-40,60)];
    e.text=@"No previews match your search.";e.textColor=C(0xA1A1AA);e.font=[UIFont systemFontOfSize:15];e.textAlignment=NSTextAlignmentCenter;
    [self.gridBox addSubview:e];self.gridBox.frame=CGRectMake(0,0,cw,140);self.grid.contentSize=self.gridBox.bounds.size;return;
  }
  for(NSInteger i=0;i<(NSInteger)list.count;i++){
    UIView *card=[self card:list[i] w:cardW h:cardH idx:i];
    card.frame=CGRectMake(pad+(i%cols)*(cardW+pad),8+(i/cols)*(cardH+pad),cardW,cardH);
    [self.gridBox addSubview:card];
  }
  CGFloat total=8+((list.count+cols-1)/cols)*(cardH+pad)+8;
  self.gridBox.frame=CGRectMake(0,0,cw,total);self.grid.contentSize=CGSizeMake(cw,total);
}
- (UIView*)card:(NSDictionary*)skin w:(CGFloat)w h:(CGFloat)h idx:(NSInteger)idx{
  UIView *card=[[UIView alloc]init];
  card.backgroundColor=C(0x17171A);card.layer.cornerRadius=14;card.layer.masksToBounds=YES;
  card.layer.borderWidth=1;card.layer.borderColor=C(0x232329).CGColor;
  CGFloat side=MIN(76,w-24);
  UIView *prev=[[UIView alloc]initWithFrame:CGRectMake((w-side)/2,10,side,side)];
  prev.layer.cornerRadius=12;prev.layer.masksToBounds=YES;[card addSubview:prev];
  CAGradientLayer *g=[CAGradientLayer layer];g.frame=prev.bounds;
  g.colors=@[(id)C([skin[@"a"]unsignedIntValue]).CGColor,(id)C([skin[@"b"]unsignedIntValue]).CGColor];
  g.startPoint=CGPointMake(0,0);g.endPoint=CGPointMake(1,1);[prev.layer addSublayer:g];
  UIImage *img=S(skin[@"i"],30);
  if(img){
    UIImageView *iv=[[UIImageView alloc]initWithImage:img];
    iv.tintColor=UIColor.whiteColor;iv.contentMode=UIViewContentModeScaleAspectFit;
    iv.frame=CGRectMake(prev.bounds.size.width/2-18,prev.bounds.size.height/2-18,36,36);[prev addSubview:iv];
  }else{
    UILabel *gl=[[UILabel alloc]initWithFrame:prev.bounds];
    gl.text=@"✦";gl.textColor=UIColor.whiteColor;gl.textAlignment=NSTextAlignmentCenter;gl.font=[UIFont systemFontOfSize:30];[prev addSubview:gl];
  }
  CGFloat nameY=10+side+8;
  UILabel *nm=[[UILabel alloc]initWithFrame:CGRectMake(12,nameY,w-24,19)];
  nm.text=skin[@"n"];nm.textColor=UIColor.whiteColor;nm.font=[UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];nm.textAlignment=NSTextAlignmentCenter;[card addSubview:nm];
  UILabel *sb=[[UILabel alloc]initWithFrame:CGRectMake(12,nameY+20,w-24,15)];
  sb.textAlignment=NSTextAlignmentCenter;
  sb.text=@"Local preview";sb.textColor=C(0x98989F);sb.font=[UIFont systemFontOfSize:11];[card addSubview:sb];
  BOOL applied=[[NSUserDefaults standardUserDefaults]boolForKey:[self key:skin[@"n"]]];
  UIButton *ap=[UIButton buttonWithType:UIButtonTypeCustom];
  ap.frame=CGRectMake(10,h-42,w-20,32);ap.layer.cornerRadius=10;ap.layer.masksToBounds=YES;ap.tag=idx;
  [ap setTitle:applied?@"Applied ✓":@"Apply" forState:UIControlStateNormal];
  ap.titleLabel.font=[UIFont systemFontOfSize:15 weight:UIFontWeightBold];
  ap.backgroundColor=applied?C(0x14532D):C(0x2ECC62);
  [ap setTitleColor:applied?C(0x2EE66B):C(0x06210F) forState:UIControlStateNormal];
  [ap addTarget:self action:@selector(applyTap:) forControlEvents:UIControlEventTouchUpInside];
  objc_setAssociatedObject(ap,@selector(applyTap:),skin[@"n"],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  [card addSubview:ap];
  return card;
}
- (void)applyTap:(UIButton*)b{
  NSString *name=objc_getAssociatedObject(b,@selector(applyTap:));if(!name)return;
  NSUserDefaults *d=[NSUserDefaults standardUserDefaults];
  for(NSDictionary *s in [self skins])[d removeObjectForKey:[self key:s[@"n"]]];
  [d setBool:YES forKey:[self key:name]];[d synchronize];
  if(self.sec==6){
    if([name containsString:@"100%"])self.panel.alpha=1;
    else if([name containsString:@"90%"])self.panel.alpha=0.9;
    else if([name containsString:@"80%"])self.panel.alpha=0.8;
  }
  UIImpactFeedbackGenerator *gen=[[UIImpactFeedbackGenerator alloc]initWithStyle:UIImpactFeedbackStyleLight];
  [gen prepare];[gen impactOccurred];
  [self fillGrid];
  [self toast:[NSString stringWithFormat:@"Applied: %@ — %@ (local preview)",[self heroName],name]];
}
- (void)restoreAll{
  NSUserDefaults *d=[NSUserDefaults standardUserDefaults];
  for(NSString *k in [d dictionaryRepresentation].allKeys)if([k hasPrefix:@"TIFFANY_"])[d removeObjectForKey:k];
  [d synchronize];self.panel.alpha=1;[self fillGrid];[self toast:@"Restored all previews"];
}
@end

__attribute__((constructor))
static void TiffanyInit(void){
  NSLog(@"[TIFFANY] Dylib loaded — LOCAL UI v0.3");
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(1.2*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
    [[Tiff shared] install];
  });
}
