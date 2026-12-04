//
//  WQLicenseUI.m
//  S禾锦助手 — 授权界面与功能拦截
//

#import "WQLicenseUI.h"
#import "WQLicense.h"
#import "WQLicenseDiag.h"
#import "HJShim.h"
#import <WebKit/WebKit.h>
#import <stdlib.h>
#import <math.h>

static UIViewController *wq_license_top_view_controller(void);

// 激活弹窗内「购买卡密」「联系客服」统一跳转地址。
// 不再使用服务器下发的 buy_link / contact_link，避免到期后与正常激活跳转不一致。
static NSString * const kWQLicensePopupLink = @"http://hejin.pw/ss.html";

// ===== 新版配色：深空蓝 + 青蓝紫渐变（对标 UI 设计原型激活弹窗）=====
static UIColor *HJTanGold(void) { return [UIColor colorWithRed:0.22 green:0.88 blue:1.00 alpha:1.0]; } // 青色（沿用函数名，改用新主色）
static UIColor *HJOrange(void)  { return [UIColor colorWithRed:0.30 green:0.55 blue:1.00 alpha:1.0]; } // 蓝色
static UIColor *HJPanelBG(void) { return [UIColor colorWithRed:0.06 green:0.12 blue:0.24 alpha:1.0]; } // 深空蓝面板

// 圆角路径：新版弹窗用大圆角，替代旧版斜切角。
static UIBezierPath *HJCutPath(CGRect r, CGFloat c)
{
    return [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:c];
}

// 四角科技感装饰（对标原型 .corner）：画在面板四角的青色直角折线。
@interface HJCornerDecoView : UIView
@end
@implementation HJCornerDecoView
- (void)drawRect:(CGRect)rect
{
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGFloat w = CGRectGetWidth(rect), h = CGRectGetHeight(rect);
    CGFloat len = 18, thick = 2.5, pad = 8;
    CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithRed:0.22 green:0.88 blue:1.0 alpha:0.75].CGColor);
    CGContextSetLineWidth(ctx, thick);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    // 左上
    CGContextMoveToPoint(ctx, pad, pad + len); CGContextAddLineToPoint(ctx, pad, pad); CGContextAddLineToPoint(ctx, pad + len, pad);
    // 右上
    CGContextMoveToPoint(ctx, w - pad - len, pad); CGContextAddLineToPoint(ctx, w - pad, pad); CGContextAddLineToPoint(ctx, w - pad, pad + len);
    // 左下
    CGContextMoveToPoint(ctx, pad, h - pad - len); CGContextAddLineToPoint(ctx, pad, h - pad); CGContextAddLineToPoint(ctx, pad + len, h - pad);
    // 右下
    CGContextMoveToPoint(ctx, w - pad - len, h - pad); CGContextAddLineToPoint(ctx, w - pad, h - pad); CGContextAddLineToPoint(ctx, w - pad, h - pad - len);
    CGContextStrokePath(ctx);
}
@end

// 斜切角面板，带金色描边。
@interface HJPanelView : UIView
@property (nonatomic, strong) CAShapeLayer *hjMask;
@property (nonatomic, strong) CAShapeLayer *hjBorder;
@end
@implementation HJPanelView
- (instancetype)init
{
    if ((self = [super init])) {
        _hjMask = [CAShapeLayer layer];
        _hjBorder = [CAShapeLayer layer];
        _hjBorder.fillColor = UIColor.clearColor.CGColor;
        _hjBorder.strokeColor = [UIColor colorWithRed:0.22 green:0.88 blue:1.0 alpha:0.5].CGColor;
        _hjBorder.lineWidth = 1.5;
        self.layer.shadowColor = [UIColor colorWithRed:0.22 green:0.88 blue:1.0 alpha:0.28].CGColor;
        self.layer.shadowRadius = 20;
        self.layer.shadowOpacity = 1;
        self.layer.shadowOffset = CGSizeMake(0, 0);
    }
    return self;
}
- (void)layoutSubviews
{
    [super layoutSubviews];
    CGPathRef path = HJCutPath(self.bounds, 26).CGPath;
    _hjMask.path = path;
    _hjBorder.path = path;
    _hjBorder.frame = self.bounds;
    if (self.layer.mask != _hjMask) self.layer.mask = _hjMask;
    if (![_hjBorder.superlayer isEqual:self.layer]) [self.layer addSublayer:_hjBorder];
}
@end

// 斜切角按钮：主按钮橙金渐变，次按钮深色描边。
@interface HJActionButton : UIButton
@property (nonatomic, strong) CAGradientLayer *hjGradient;
@property (nonatomic, strong) CAShapeLayer *hjMask;
@property (nonatomic, strong) CAShapeLayer *hjBorder;
@end
@implementation HJActionButton
- (instancetype)initAsPrimary:(BOOL)primary
{
    if ((self = [super initWithFrame:CGRectZero])) {
        _hjGradient = [CAGradientLayer layer];
        _hjMask = [CAShapeLayer layer];
        _hjBorder = [CAShapeLayer layer];
        _hjBorder.fillColor = UIColor.clearColor.CGColor;
        _hjBorder.lineWidth = 1.2;
        if (primary) {
            // 青 → 蓝 → 紫 渐变（对标原型 .primary 按钮）
            _hjGradient.colors = @[
                (id)[UIColor colorWithRed:0.22 green:0.88 blue:1.0 alpha:1.0].CGColor,
                (id)[UIColor colorWithRed:0.30 green:0.55 blue:1.0 alpha:1.0].CGColor,
                (id)[UIColor colorWithRed:0.55 green:0.42 blue:1.0 alpha:1.0].CGColor];
            _hjGradient.startPoint = CGPointMake(0, 0.5);
            _hjGradient.endPoint = CGPointMake(1, 0.5);
            [self setTitleColor:[UIColor colorWithRed:0.02 green:0.06 blue:0.12 alpha:1.0] forState:UIControlStateNormal];
            _hjBorder.strokeColor = [UIColor clearColor].CGColor;
        } else {
            _hjGradient.colors = @[
                (id)[UIColor colorWithRed:0.10 green:0.18 blue:0.34 alpha:1.0].CGColor,
                (id)[UIColor colorWithRed:0.06 green:0.12 blue:0.24 alpha:1.0].CGColor];
            [self setTitleColor:[UIColor colorWithRed:0.68 green:0.76 blue:0.91 alpha:1.0] forState:UIControlStateNormal];
            _hjBorder.strokeColor = [[UIColor colorWithRed:0.22 green:0.88 blue:1.0 alpha:1.0] colorWithAlphaComponent:0.45].CGColor;
        }
        [self.layer insertSublayer:_hjGradient atIndex:0];
        self.titleLabel.font = [UIFont boldSystemFontOfSize:16];
        self.titleLabel.numberOfLines = 1;
        self.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    }
    return self;
}
- (void)layoutSubviews
{
    [super layoutSubviews];
    _hjGradient.frame = self.bounds;
    CGPathRef path = HJCutPath(self.bounds, 9).CGPath;
    _hjMask.path = path;
    _hjBorder.path = path;
    _hjBorder.frame = self.bounds;
    if (self.layer.mask != _hjMask) self.layer.mask = _hjMask;
    if (![_hjBorder.superlayer isEqual:self.layer]) [self.layer addSublayer:_hjBorder];
}
@end

// 准星徽标：十字准星 + 圆环，用矢量绘制，不依赖图片资源。
@interface HJCrosshairView : UIView
@end
@implementation HJCrosshairView
- (void)drawRect:(CGRect)rect
{
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGFloat cx = CGRectGetMidX(rect), cy = CGRectGetMidY(rect);
    CGFloat outer = MIN(CGRectGetWidth(rect), CGRectGetHeight(rect)) * 0.42;
    UIColor *gold = HJTanGold();
    CGContextSetStrokeColorWithColor(ctx, gold.CGColor);
    CGContextSetLineWidth(ctx, 2.0);
    // 圆环
    CGContextStrokeEllipseInRect(ctx, CGRectMake(cx - outer, cy - outer, outer * 2, outer * 2));
    // 十字线（四段，中间留空）
    CGFloat gap = outer * 0.28, arm = outer * 0.55;
    CGContextMoveToPoint(ctx, cx, cy - gap);
    CGContextAddLineToPoint(ctx, cx, cy - gap - arm);
    CGContextMoveToPoint(ctx, cx, cy + gap);
    CGContextAddLineToPoint(ctx, cx, cy + gap + arm);
    CGContextMoveToPoint(ctx, cx - gap, cy);
    CGContextAddLineToPoint(ctx, cx - gap - arm, cy);
    CGContextMoveToPoint(ctx, cx + gap, cy);
    CGContextAddLineToPoint(ctx, cx + gap + arm, cy);
    CGContextStrokePath(ctx);
    // 中心点
    CGContextSetFillColorWithColor(ctx, HJOrange().CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(cx - 2.5, cy - 2.5, 5, 5));
}
@end

// 激活徽章：旋转虚线环 + 双层六边形 + 锁形核心，青蓝配色（对标原型 .emblem）。
@interface HJEmblemView : UIView
@property (nonatomic, strong) CAShapeLayer *spinRing;
@end
@implementation HJEmblemView
- (instancetype)init
{
    if ((self = [super init])) {
        _spinRing = [CAShapeLayer layer];
        _spinRing.fillColor = UIColor.clearColor.CGColor;
        _spinRing.strokeColor = [UIColor colorWithRed:0.22 green:0.88 blue:1.0 alpha:0.45].CGColor;
        _spinRing.lineWidth = 1.2;
        _spinRing.lineDashPattern = @[@3, @4];
        [self.layer addSublayer:_spinRing];
        CABasicAnimation *spin = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
        spin.toValue = @(M_PI * 2);
        spin.duration = 14;
        spin.repeatCount = HUGE_VALF;
        [_spinRing addAnimation:spin forKey:@"spin"];
    }
    return self;
}
- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect r = self.bounds;
    _spinRing.frame = r;
    _spinRing.path = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(r, 2, 2)].CGPath;
}
- (void)drawRect:(CGRect)rect
{
    CGContextRef c = UIGraphicsGetCurrentContext();
    CGFloat scale = MIN(CGRectGetWidth(rect), CGRectGetHeight(rect)) / 100.0;
    CGContextTranslateCTM(c, CGRectGetMidX(rect), CGRectGetMidY(rect));
    CGContextScaleCTM(c, scale, scale);
    CGContextTranslateCTM(c, -50, -50);

    UIColor *cyan = [UIColor colorWithRed:0.22 green:0.88 blue:1.0 alpha:1.0];
    UIColor *blue = [UIColor colorWithRed:0.30 green:0.55 blue:1.0 alpha:1.0];

    // 外六边形
    UIBezierPath *hex = [UIBezierPath bezierPath];
    [hex moveToPoint:CGPointMake(50, 8)];
    [hex addLineToPoint:CGPointMake(86, 29)];
    [hex addLineToPoint:CGPointMake(86, 71)];
    [hex addLineToPoint:CGPointMake(50, 92)];
    [hex addLineToPoint:CGPointMake(14, 71)];
    [hex addLineToPoint:CGPointMake(14, 29)];
    [hex closePath];
    CGContextSetFillColorWithColor(c, [UIColor colorWithRed:0.04 green:0.10 blue:0.22 alpha:1].CGColor);
    CGContextAddPath(c, hex.CGPath); CGContextFillPath(c);
    CGContextSetStrokeColorWithColor(c, cyan.CGColor);
    CGContextSetLineWidth(c, 2); CGContextAddPath(c, hex.CGPath); CGContextStrokePath(c);

    // 内六边形
    UIBezierPath *inner = [UIBezierPath bezierPath];
    [inner moveToPoint:CGPointMake(50, 20)];
    [inner addLineToPoint:CGPointMake(76, 35)];
    [inner addLineToPoint:CGPointMake(76, 65)];
    [inner addLineToPoint:CGPointMake(50, 80)];
    [inner addLineToPoint:CGPointMake(24, 65)];
    [inner addLineToPoint:CGPointMake(24, 35)];
    [inner closePath];
    CGContextSetStrokeColorWithColor(c, [blue colorWithAlphaComponent:0.7].CGColor);
    CGContextSetLineWidth(c, 1.2); CGContextAddPath(c, inner.CGPath); CGContextStrokePath(c);

    // 锁形核心：锁环 + 锁体 + 钥匙孔
    CGContextSetStrokeColorWithColor(c, cyan.CGColor);
    CGContextSetLineWidth(c, 3.4);
    CGContextSetLineCap(c, kCGLineCapRound);
    CGContextAddArc(c, 50, 44, 9, M_PI, 0, 0); // 上半环
    CGContextStrokePath(c);
    UIBezierPath *body = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(38, 44, 24, 20) cornerRadius:4];
    CGContextSetFillColorWithColor(c, [cyan colorWithAlphaComponent:0.22].CGColor);
    CGContextAddPath(c, body.CGPath); CGContextFillPath(c);
    CGContextSetStrokeColorWithColor(c, cyan.CGColor);
    CGContextSetLineWidth(c, 3); CGContextAddPath(c, body.CGPath); CGContextStrokePath(c);
    CGContextSetFillColorWithColor(c, cyan.CGColor);
    CGContextFillEllipseInRect(c, CGRectMake(47.5, 49, 5, 5));
    CGContextFillRect(c, CGRectMake(49, 52, 2, 7));
}
@end

// 卡密输入框左侧钥匙图标
@interface HJKeyIconView : UIView
@end
@implementation HJKeyIconView
- (void)drawRect:(CGRect)rect
{
    CGContextRef c = UIGraphicsGetCurrentContext();
    CGFloat s = MIN(CGRectGetWidth(rect), CGRectGetHeight(rect)) / 24.0;
    CGContextScaleCTM(c, s, s);
    CGContextSetStrokeColorWithColor(c, [HJTanGold() colorWithAlphaComponent:0.8].CGColor);
    CGContextSetLineWidth(c, 1.7);
    CGContextStrokeEllipseInRect(c, CGRectMake(2, 2, 13, 13));
    CGContextMoveToPoint(c, 11, 11); CGContextAddLineToPoint(c, 21, 21);
    CGContextMoveToPoint(c, 16, 16); CGContextAddLineToPoint(c, 19, 13);
    CGContextMoveToPoint(c, 19, 19); CGContextAddLineToPoint(c, 22, 16);
    CGContextStrokePath(c);
}
@end

static NSString *wq_license_msg_string(id value)
{
    if (!value || [value isKindOfClass:NSNull.class]) return nil;
    return [value isKindOfClass:NSString.class] ? (NSString *)value : [value description];
}

// 被授权门拦截的操作：激活成功后自动继续，避免用户再点一次。
static void (^wq_license_pending_action)(void) = nil;

static BOOL wq_license_has_pending(void)
{
    return wq_license_pending_action != nil;
}

static void wq_license_run_pending(void)
{
    void (^action)(void) = wq_license_pending_action;
    wq_license_pending_action = nil;
    if (!action) return;
    // 关键：激活成功后弹窗正在 dismiss，若立刻 present 下一个控制器会与
    // dismiss/alert 动画重叠，UIKit 抛 "presentation in progress" 异常导致闪退。
    // 延迟并确认顶层无正在展示的弹窗后再执行。
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIViewController *top = wq_license_top_view_controller();
        if (top && top.presentedViewController && !top.presentedViewController.isBeingDismissed) {
            // 仍有弹窗在展示，放弃本次自动续跑，让用户再点一次，避免崩溃。
            return;
        }
        action();
    });
}

static UIViewController *wq_license_top_view_controller(void)
{
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] || scene.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (!window.isKeyWindow) continue;
            UIViewController *top = window.rootViewController;
            while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
            return top;
        }
    }
    return nil;
}

static void wq_license_open_link(NSString *string)
{
    if (!string.length) return;
    NSURL *url = [NSURL URLWithString:string];
    if (!url) return;
    if ([url.scheme.lowercaseString isEqualToString:@"http"] || [url.scheme.lowercaseString isEqualToString:@"https"]) {
        if ([UIApplication.sharedApplication canOpenURL:url])
            [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];
    }
}

#pragma mark - DIY HTML 授权页

@interface WQLicenseDIYViewController : UIViewController <WKScriptMessageHandler, WKNavigationDelegate>
- (instancetype)initWithHTML:(NSString *)html info:(WQLicenseInfo *)info title:(NSString *)title;
@end

@implementation WQLicenseDIYViewController {
    WKWebView *_web;
    UIActivityIndicatorView *_spinner;
    WQLicenseInfo *_info;
}

- (instancetype)initWithHTML:(NSString *)html info:(WQLicenseInfo *)info title:(NSString *)title
{
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _info = info;
        self.title = title.length ? title : WQVerbatim(@"授权验证");
        WKUserContentController *content = [WKUserContentController new];
        [content addScriptMessageHandler:self name:@"wqLicense"];
        WKWebViewConfiguration *config = [WKWebViewConfiguration new];
        config.userContentController = content;
        _web = [[WKWebView alloc] initWithFrame:CGRectZero configuration:config];
        _web.translatesAutoresizingMaskIntoConstraints = NO;
        _web.navigationDelegate = self;
        [self.view addSubview:_web];
        [NSLayoutConstraint activateConstraints:@[
            [_web.topAnchor constraintEqualToAnchor:self.view.topAnchor],
            [_web.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
            [_web.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
            [_web.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        ]];
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel
                                                                                             target:self
                                                                                             action:@selector(close)];
        [_web loadHTMLString:html ?: @"" baseURL:[NSURL URLWithString:@"https://yz.1108.top/"]];

        _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        _spinner.translatesAutoresizingMaskIntoConstraints = NO;
        _spinner.hidesWhenStopped = YES;
        [self.view addSubview:_spinner];
        [NSLayoutConstraint activateConstraints:@[
            [_spinner.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
            [_spinner.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
        ]];
        [_spinner startAnimating];
    }
    return self;
}

- (void)close
{
    wq_license_pending_action = nil;
    [self dismissViewControllerAnimated:YES completion:nil];
}

// 给 DIY HTML 注入约定元素 ID 的绑定脚本（文档约定：card-input / activate-btn /
// buy-btn / contact-btn / notice-box）。若页面没写这些元素则静默跳过。
static NSString *wq_license_js_literal(NSString *text)
{
    NSData *data = [NSJSONSerialization dataWithJSONObject:text ?: @"" options:0 error:nil];
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"\"\"";
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *__unused)navigation
{
    [_spinner stopAnimating];
    // 严格按幺幺零文档「弹窗 DIY → 客户端处理逻辑」接入：
    // HTML 原样使用服务器下发的 popup_diy.html_code，客户端只按约定元素 ID 绑定事件。
    // 不注入公告、不改写 HTML、不拦截 HTML 自带逻辑。
    NSString *notice = _info.notice ?: @"";
    NSString *js = [NSString stringWithFormat:
        @"(function(){"
        "if(window.__wqLicenseBound)return;window.__wqLicenseBound=1;"
        "var ci=document.getElementById('card-input');if(ci && !ci.value)ci.value=%@;"
        "var rc=document.getElementById('remember-card');if(rc)rc.checked=true;"
        "var n=document.getElementById('notice-box');"
        "if(!n){n=document.createElement('div');n.id='notice-box';"
        "var host=document.querySelector('[data-display]')||document.body;"
        "if(host.firstChild)host.insertBefore(n,host.firstChild);else host.appendChild(n);}"
        "if(n && !n.innerText.trim())n.innerText=%@;"
        "var b=document.getElementById('buy-btn');if(b && !%@)b.style.display='none';"
        "var c=document.getElementById('contact-btn');if(c && !%@)c.style.display='none';"
        "var a=document.getElementById('activate-btn');if(a)a.addEventListener('click',function(e){"
        "e.preventDefault();"
        "var i=document.getElementById('card-input');var r=document.getElementById('remember-card');"
        "window.webkit.messageHandlers.wqLicense.postMessage({action:'activate',card:i?i.value:'',remember:r?!!r.checked:false});});"
        "var bb=document.getElementById('buy-btn');if(bb)bb.addEventListener('click',function(e){e.preventDefault();"
        "window.webkit.messageHandlers.wqLicense.postMessage({action:'buy'});});"
        "var cc=document.getElementById('contact-btn');if(cc)cc.addEventListener('click',function(e){e.preventDefault();"
        "window.webkit.messageHandlers.wqLicense.postMessage({action:'contact'});});"
        "})();",
        wq_license_js_literal(notice),
        wq_license_js_literal(kWQLicensePopupLink),
        wq_license_js_literal(kWQLicensePopupLink),
        wq_license_js_literal([WQLicense shared].savedCard)];
    [webView evaluateJavaScript:js completionHandler:nil];
}

- (void)webView:(WKWebView *__unused)webView didFailNavigation:(WKNavigation *__unused)navigation withError:(NSError *__unused)error
{
    [_spinner stopAnimating];
}

- (void)webView:(WKWebView *__unused)webView didFailProvisionalNavigation:(WKNavigation *__unused)navigation withError:(NSError *__unused)error
{
    [_spinner stopAnimating];
}

- (void)userContentController:(WKUserContentController *__unused)userContentController didReceiveScriptMessage:(WKScriptMessage *)message
{
    if (![message.body isKindOfClass:NSDictionary.class]) return;
    NSDictionary *body = (NSDictionary *)message.body;
    NSString *action = wq_license_msg_string(body[@"action"]);
    wq_diag_log(@"DIY message action=%@", action ?: @"(nil)");
    if ([action isEqualToString:@"buy"]) { wq_license_open_link(kWQLicensePopupLink); return; }
    if ([action isEqualToString:@"contact"]) { wq_license_open_link(kWQLicensePopupLink); return; }
    if (![action isEqualToString:@"activate"]) return;

    NSString *card = wq_license_msg_string(body[@"card"]) ?: @"";
    card = [card stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!card.length) { wq_alert(self, WQVerbatim(@"授权验证"), WQVerbatim(@"请输入卡密。")); return; }
    wq_diag_log(@"DIY activate tapped, card length=%lu", (unsigned long)card.length);
    [_spinner startAnimating];
    __weak typeof(self) weakSelf = self;
    [[WQLicense shared] activateWithCard:card completion:^(WQLicenseInfo *info, NSString *error) {
        typeof(self) self = weakSelf;
        if (!self) return;
        [self->_spinner stopAnimating];
        wq_diag_log(@"DIY activate callback: error=%@ state=%ld", error ?: @"(nil)", (long)info.state);
        if (error) {
            wq_alert(self, WQVerbatim(@"授权验证"), error);
            return;
        }
        // 提示文案固定，不随服务器 msg 变化：到期后重新激活与首次激活表现一致。
        // 服务器原始 msg 仅写入诊断日志，便于排查，不再显示在界面。
        wq_diag_log(@"DIY activate result msg=%@", info.message ?: @"(nil)");
        if (info.state == WQLicenseStateActive || info.state == WQLicenseStateTrial) {
            BOOL hasPending = wq_license_has_pending();
            [self dismissViewControllerAnimated:YES completion:^{
                if (hasPending) {
                    // 有被拦截的操作：只续跑它，不弹成功提示，避免两次 present 冲突崩溃。
                    wq_license_run_pending();
                } else {
                    wq_alert(wq_license_top_view_controller(), WQVerbatim(@"授权验证"), WQVerbatim(@"激活成功"));
                }
            }];
        } else {
            wq_alert(self, WQVerbatim(@"授权验证"), WQVerbatim(@"激活失败"));
        }
    }];
}

@end

#pragma mark - 默认卡密弹窗（自定义卡片样式）

@interface WQLicenseAuthViewController : UIViewController <UITextFieldDelegate>
- (instancetype)initWithInfo:(WQLicenseInfo *)info;
@end

@implementation WQLicenseAuthViewController {
    WQLicenseInfo *_info;
    UITextField *_cardField;
    UILabel *_msgLabel;
    HJActionButton *_activateButton;
    NSLayoutConstraint *_cardWidth;
    NSLayoutConstraint *_cardCenterY;
    UIActivityIndicatorView *_spinner;
    BOOL _activating;
}

- (instancetype)initWithInfo:(WQLicenseInfo *)info
{
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _info = info ?: [WQLicenseInfo new];
        self.modalPresentationStyle = UIModalPresentationOverFullScreen;
        self.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
        // 未授权时禁止下拉/手势关闭，必须激活或退出应用。
        self.modalInPresentation = YES;
    }
    return self;
}

- (UILabel *)labelWithText:(NSString *)text font:(UIFont *)font color:(UIColor *)color
{
    UILabel *l = [[UILabel alloc] init];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    l.text = WQVerbatim(text);
    l.font = font;
    l.textColor = color;
    l.textAlignment = NSTextAlignmentCenter;
    l.numberOfLines = 1;
    return l;
}

- (UIView *)ruleView
{
    UIView *r = [[UIView alloc] init];
    r.translatesAutoresizingMaskIntoConstraints = NO;
    [r.heightAnchor constraintEqualToConstant:10].active = YES;
    UIView *line1 = [[UIView alloc] init];
    line1.translatesAutoresizingMaskIntoConstraints = NO;
    line1.backgroundColor = [HJTanGold() colorWithAlphaComponent:0.35];
    UIView *line2 = [[UIView alloc] init];
    line2.translatesAutoresizingMaskIntoConstraints = NO;
    line2.backgroundColor = [HJTanGold() colorWithAlphaComponent:0.35];
    UIView *diamond = [[UIView alloc] init];
    diamond.translatesAutoresizingMaskIntoConstraints = NO;
    diamond.backgroundColor = HJOrange();
    diamond.transform = CGAffineTransformMakeRotation(M_PI_4);
    [r addSubview:line1]; [r addSubview:line2]; [r addSubview:diamond];
    [NSLayoutConstraint activateConstraints:@[
        [line1.leadingAnchor constraintEqualToAnchor:r.leadingAnchor],
        [line1.trailingAnchor constraintEqualToAnchor:diamond.leadingAnchor constant:-10],
        [line1.centerYAnchor constraintEqualToAnchor:r.centerYAnchor],
        [line1.heightAnchor constraintEqualToConstant:1],
        [line2.leadingAnchor constraintEqualToAnchor:diamond.trailingAnchor constant:10],
        [line2.trailingAnchor constraintEqualToAnchor:r.trailingAnchor],
        [line2.centerYAnchor constraintEqualToAnchor:r.centerYAnchor],
        [line2.heightAnchor constraintEqualToConstant:1],
        [diamond.centerXAnchor constraintEqualToAnchor:r.centerXAnchor],
        [diamond.centerYAnchor constraintEqualToAnchor:r.centerYAnchor],
        [diamond.widthAnchor constraintEqualToConstant:6],
        [diamond.heightAnchor constraintEqualToConstant:6],
    ]];
    return r;
}

// 卡密清洗：自动大写、去掉空白，但保留用户输入的 '-' 格式。
// 服务器两种卡密格式都可能存在（TEST-HHLB-Q3ZT / TESTOG05N9NT），不能把 '-' 直接删掉。
- (NSString *)sanitizedCard:(NSString *)text
{
    NSMutableString *m = [NSMutableString string];
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar ch = [text characterAtIndex:i];
        if (ch >= '0' && ch <= '9') {
            [m appendFormat:@"%c", (char)ch];
        } else if (ch >= 'a' && ch <= 'z') {
            [m appendFormat:@"%c", (char)(ch - 'a' + 'A')];
        } else if (ch >= 'A' && ch <= 'Z') {
            [m appendFormat:@"%c", (char)ch];
        } else if (ch == '-' && m.length && [m characterAtIndex:m.length - 1] != '-') {
            [m appendString:@"-"];
        }
    }
    while (m.length && [m characterAtIndex:m.length - 1] == '-') {
        [m deleteCharactersInRange:NSMakeRange(m.length - 1, 1)];
    }
    return m;
}

// 只保留字母数字，用于长度校验与生成另一种格式。
- (NSString *)plainCard:(NSString *)text
{
    NSMutableString *m = [NSMutableString string];
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar ch = [text characterAtIndex:i];
        if (ch >= '0' && ch <= '9') [m appendFormat:@"%c", (char)ch];
        else if (ch >= 'a' && ch <= 'z') [m appendFormat:@"%c", (char)(ch - 'a' + 'A')];
        else if (ch >= 'A' && ch <= 'Z') [m appendFormat:@"%c", (char)ch];
    }
    return m;
}

// 服务器可能要求带 '-' 或不带 '-'，失败后自动尝试另一种写法。
- (NSString *)alternateCardForCard:(NSString *)card
{
    NSString *plain = [self plainCard:card];
    if ([card rangeOfString:@"-"].location != NSNotFound) {
        return plain.length ? plain : nil;
    }
    if (plain.length == 12) {
        return [NSString stringWithFormat:@"%@-%@-%@",
                [plain substringToIndex:4],
                [plain substringWithRange:NSMakeRange(4, 4)],
                [plain substringFromIndex:8]];
    }
    return nil;
}


- (void)showMessage:(NSString *)text error:(BOOL)error
{
    _msgLabel.text = WQVerbatim(text);
    _msgLabel.textColor = error ? [UIColor colorWithRed:1.0 green:0.55 blue:0.60 alpha:1.0]
                                : [UIColor colorWithWhite:0.62 alpha:1.0];
}

- (HJActionButton *)buttonWithTitle:(NSString *)title action:(SEL)action primary:(BOOL)primary
{
    HJActionButton *b = [[HJActionButton alloc] initAsPrimary:primary];
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [b setTitle:WQVerbatim(title) forState:UIControlStateNormal];
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.clearColor;

    UIView *dim = [[UIView alloc] init];
    dim.translatesAutoresizingMaskIntoConstraints = NO;
    dim.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.78];
    [self.view addSubview:dim];
    [NSLayoutConstraint activateConstraints:@[
        [dim.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [dim.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [dim.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [dim.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
    ]];

    HJPanelView *card = [[HJPanelView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = HJPanelBG();
    [self.view addSubview:card];

    // 四角科技感装饰（对标原型弹窗四角折线）
    HJCornerDecoView *cornerDeco = [[HJCornerDecoView alloc] init];
    cornerDeco.translatesAutoresizingMaskIntoConstraints = NO;
    cornerDeco.backgroundColor = UIColor.clearColor;
    cornerDeco.opaque = NO;
    cornerDeco.userInteractionEnabled = NO;
    [card addSubview:cornerDeco];
    [NSLayoutConstraint activateConstraints:@[
        [cornerDeco.topAnchor constraintEqualToAnchor:card.topAnchor],
        [cornerDeco.bottomAnchor constraintEqualToAnchor:card.bottomAnchor],
        [cornerDeco.leadingAnchor constraintEqualToAnchor:card.leadingAnchor],
        [cornerDeco.trailingAnchor constraintEqualToAnchor:card.trailingAnchor],
    ]];
    _cardWidth = [card.widthAnchor constraintEqualToConstant:340];
    _cardWidth.priority = UILayoutPriorityRequired;
    _cardCenterY = [card.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor];
    [NSLayoutConstraint activateConstraints:@[
        [card.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        _cardWidth, _cardCenterY,
    ]];

    // 顶栏
    UIView *top = [[UIView alloc] init];
    top.translatesAutoresizingMaskIntoConstraints = NO;
    [top.heightAnchor constraintEqualToConstant:22].active = YES;
    UILabel *secure = [self labelWithText:@"● 安全通道   卡密验证"
                                     font:[UIFont systemFontOfSize:10]
                                    color:[HJTanGold() colorWithAlphaComponent:0.8]];
    secure.textAlignment = NSTextAlignmentLeft;
    [top addSubview:secure];
    [NSLayoutConstraint activateConstraints:@[
        [secure.leadingAnchor constraintEqualToAnchor:top.leadingAnchor constant:2],
        [secure.centerYAnchor constraintEqualToAnchor:top.centerYAnchor],
    ]];

    HJEmblemView *emblem = [[HJEmblemView alloc] init];
    emblem.translatesAutoresizingMaskIntoConstraints = NO;
    emblem.backgroundColor = UIColor.clearColor;
    emblem.opaque = NO;
    [emblem.heightAnchor constraintEqualToConstant:120].active = YES;
    [emblem.widthAnchor constraintEqualToConstant:120].active = YES;

    UILabel *title = [self labelWithText:@"激活软件"
                                    font:[UIFont boldSystemFontOfSize:26]
                                   color:HJTanGold()];
    UILabel *kicker = [self labelWithText:@"请输入卡密以激活全部功能"
                                     font:[UIFont systemFontOfSize:11]
                                    color:[[UIColor colorWithRed:0.66 green:0.76 blue:0.91 alpha:1.0] colorWithAlphaComponent:0.85]];
    UIView *rule = [self ruleView];

    _msgLabel = [self labelWithText:@"一机一码 · 联网验证"
                               font:[UIFont systemFontOfSize:12]
                              color:[UIColor colorWithWhite:0.62 alpha:1.0]];
    [_msgLabel.heightAnchor constraintEqualToConstant:18].active = YES;

    // 输入框
    UIView *field = [[UIView alloc] init];
    field.translatesAutoresizingMaskIntoConstraints = NO;
    field.backgroundColor = [UIColor colorWithWhite:0.07 alpha:1.0];
    field.layer.cornerRadius = 5;
    field.layer.borderWidth = 1;
    field.layer.borderColor = [[UIColor whiteColor] colorWithAlphaComponent:0.12].CGColor;
    [field.heightAnchor constraintEqualToConstant:46].active = YES;
    HJKeyIconView *key = [[HJKeyIconView alloc] init];
    key.translatesAutoresizingMaskIntoConstraints = NO;
    key.backgroundColor = UIColor.clearColor;
    key.opaque = NO;
    [key.widthAnchor constraintEqualToConstant:20].active = YES;
    [key.heightAnchor constraintEqualToConstant:20].active = YES;
    _cardField = [[UITextField alloc] init];
    _cardField.translatesAutoresizingMaskIntoConstraints = NO;
    _cardField.placeholder = WQVerbatim(@"请输入卡密");
    _cardField.borderStyle = UITextBorderStyleNone;
    _cardField.backgroundColor = UIColor.clearColor;
    _cardField.font = [UIFont fontWithName:@"Menlo" size:14];
    _cardField.textColor = HJTanGold();
    _cardField.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;
    _cardField.autocorrectionType = UITextAutocorrectionTypeNo;
    _cardField.spellCheckingType = UITextSpellCheckingTypeNo;
    _cardField.returnKeyType = UIReturnKeyGo;
    _cardField.delegate = self;
    UIButton *paste = [UIButton buttonWithType:UIButtonTypeCustom];
    paste.translatesAutoresizingMaskIntoConstraints = NO;
    [paste setTitle:WQVerbatim(@"粘贴") forState:UIControlStateNormal];
    [paste setTitleColor:HJOrange() forState:UIControlStateNormal];
    paste.titleLabel.font = [UIFont systemFontOfSize:12];
    paste.backgroundColor = [HJOrange() colorWithAlphaComponent:0.12];
    paste.layer.cornerRadius = 4;
    [paste addTarget:self action:@selector(pasteTapped) forControlEvents:UIControlEventTouchUpInside];
    [paste.widthAnchor constraintEqualToConstant:54].active = YES;
    [paste.heightAnchor constraintEqualToConstant:30].active = YES;
    [field addSubview:key]; [field addSubview:_cardField]; [field addSubview:paste];
    [NSLayoutConstraint activateConstraints:@[
        [key.leadingAnchor constraintEqualToAnchor:field.leadingAnchor constant:12],
        [key.centerYAnchor constraintEqualToAnchor:field.centerYAnchor],
        [_cardField.leadingAnchor constraintEqualToAnchor:key.trailingAnchor constant:10],
        [_cardField.trailingAnchor constraintEqualToAnchor:paste.leadingAnchor constant:-8],
        [_cardField.topAnchor constraintEqualToAnchor:field.topAnchor],
        [_cardField.bottomAnchor constraintEqualToAnchor:field.bottomAnchor],
        [paste.trailingAnchor constraintEqualToAnchor:field.trailingAnchor constant:-8],
        [paste.centerYAnchor constraintEqualToAnchor:field.centerYAnchor],
    ]];

    _activateButton = [self buttonWithTitle:@"立即激活" action:@selector(activateTapped) primary:YES];
    [_activateButton.heightAnchor constraintEqualToConstant:50].active = YES;

    HJActionButton *buy = [self buttonWithTitle:@"购买卡密" action:@selector(buyTapped) primary:NO];
    HJActionButton *contact = [self buttonWithTitle:@"联系客服" action:@selector(contactTapped) primary:NO];
    [buy.heightAnchor constraintEqualToConstant:42].active = YES;
    [contact.heightAnchor constraintEqualToConstant:42].active = YES;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[buy, contact]];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.axis = UILayoutConstraintAxisHorizontal;
    row.distribution = UIStackViewDistributionFillEqually;
    row.spacing = 10;

    UIButton *quit = [UIButton buttonWithType:UIButtonTypeCustom];
    quit.translatesAutoresizingMaskIntoConstraints = NO;
    [quit setTitle:WQVerbatim(@"退出应用") forState:UIControlStateNormal];
    [quit setTitleColor:[UIColor colorWithWhite:0.62 alpha:1.0] forState:UIControlStateNormal];
    quit.titleLabel.font = [UIFont systemFontOfSize:12];
    [quit addTarget:self action:@selector(quitTapped) forControlEvents:UIControlEventTouchUpInside];
    [quit.heightAnchor constraintEqualToConstant:26].active = YES;

    UILabel *hint = [self labelWithText:@"卡密请联系客服获取 · 请勿泄露给他人"
                                   font:[UIFont systemFontOfSize:10]
                                  color:[UIColor colorWithWhite:0.36 alpha:1.0]];
    UIView *footLine = [[UIView alloc] init];
    footLine.translatesAutoresizingMaskIntoConstraints = NO;
    footLine.backgroundColor = [[UIColor whiteColor] colorWithAlphaComponent:0.06];
    [footLine.heightAnchor constraintEqualToConstant:1].active = YES;
    UILabel *foot = [self labelWithText:@"禾锦助手 · v1.2"
                                   font:[UIFont systemFontOfSize:9]
                                  color:[UIColor colorWithWhite:0.28 alpha:1.0]];

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[
        top, emblem, title, kicker, rule, _msgLabel, field, _activateButton, row, quit, hint, footLine, foot
    ]];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentFill;
    stack.spacing = 10;
    [stack setCustomSpacing:6 afterView:top];
    [stack setCustomSpacing:4 afterView:title];
    [stack setCustomSpacing:16 afterView:rule];
    [stack setCustomSpacing:10 afterView:field];
    [stack setCustomSpacing:8 afterView:row];
    [stack setCustomSpacing:12 afterView:quit];
    [card addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:card.topAnchor constant:20],
        [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-18],
        [stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:20],
        [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-20],
    ]];

    _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    _spinner.color = HJOrange();
    _spinner.translatesAutoresizingMaskIntoConstraints = NO;
    _spinner.hidesWhenStopped = YES;
    _spinner.backgroundColor = [UIColor colorWithWhite:0.05 alpha:0.9];
    _spinner.layer.cornerRadius = 10;
    [card addSubview:_spinner];
    [NSLayoutConstraint activateConstraints:@[
        [_spinner.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
        [_spinner.centerYAnchor constraintEqualToAnchor:card.centerYAnchor],
    ]];
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    CGFloat viewW = CGRectGetWidth(self.view.bounds);
    CGFloat available = viewW - 40.0;
    if (available < 280.0) available = MAX(240.0, viewW - 16.0);
    CGFloat width = MIN(340.0, available);
    if (fabs(_cardWidth.constant - width) > 0.5) _cardWidth.constant = width;
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(keyboardWillShow:) name:UIKeyboardWillShowNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(keyboardWillHide:) name:UIKeyboardWillHideNotification object:nil];
    // 已激活后再次点右上角“激活”：自动回填本机保存的卡密，无需重新输入。
    NSString *saved = [WQLicense shared].savedCard;
    if (saved.length && !_cardField.text.length) _cardField.text = saved;
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)keyboardWillShow:(NSNotification *)note
{
    CGRect kb = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGFloat overlap = CGRectGetHeight(self.view.bounds) - CGRectGetMinY(kb);
    _cardCenterY.constant = -MIN(110, overlap / 2);
}

- (void)keyboardWillHide:(NSNotification *__unused)note
{
    _cardCenterY.constant = 0;
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField
{
    [textField resignFirstResponder];
    [self activateTapped];
    return YES;
}

- (void)pasteTapped
{
    dispatch_async(dispatch_get_main_queue(), ^{
        NSString *text = @"";
        @try {
            text = [UIPasteboard generalPasteboard].string ?: @"";
        } @catch (__unused NSException *e) {
            text = @"";
        }
        NSString *card = [self sanitizedCard:text];
        if (card.length) {
            self->_cardField.text = card;
            [self showMessage:@"卡密已粘贴，点击激活继续" error:NO];
        } else {
            [self showMessage:@"请长按输入框粘贴卡密" error:NO];
        }
    });
}

- (void)submitCard:(NSString *)card fallback:(NSString *)fallback
{
    __weak typeof(self) weakSelf = self;
    wq_diag_log(@"native activate submit card=%@ fallback=%@", card, fallback ?: @"(nil)");
    [[WQLicense shared] activateWithCard:card completion:^(WQLicenseInfo *info, NSString *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            if (!strongSelf) return;
            wq_diag_log(@"native activate callback card=%@ error=%@ state=%ld msg=%@", card, error ?: @"(nil)", (long)info.state, info.message ?: @"(nil)");
            // 第一种格式失败时，自动用另一种格式再试一次。
            BOOL activated = info.state == WQLicenseStateActive || info.state == WQLicenseStateTrial;
            if ((error || !activated) && fallback.length) {
                [strongSelf showMessage:@"正在尝试另一种卡密格式…" error:NO];
                [strongSelf submitCard:fallback fallback:nil];
                return;
            }
            strongSelf->_activating = NO;
            strongSelf->_activateButton.enabled = YES;
            [strongSelf->_spinner stopAnimating];
            if (error) {
                [strongSelf->_activateButton setTitle:WQVerbatim(@"激活") forState:UIControlStateNormal];
                [strongSelf showMessage:error error:YES];
                return;
            }
            if (info.state == WQLicenseStateActive || info.state == WQLicenseStateTrial) {
                BOOL hasPending = wq_license_has_pending();
                [strongSelf->_activateButton setTitle:WQVerbatim(@"已激活") forState:UIControlStateNormal];
                [strongSelf showMessage:@"激活成功，欢迎归队，祝你把把吃鸡" error:NO];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    [strongSelf dismissViewControllerAnimated:YES completion:^{
                        if (hasPending) wq_license_run_pending();
                    }];
                });
            } else {
                [strongSelf->_activateButton setTitle:WQVerbatim(@"激活") forState:UIControlStateNormal];
                [strongSelf showMessage:@"卡密无效或已被使用" error:YES];
            }
        });
    }];
}

- (void)activateTapped
{
    [self.view endEditing:YES];
    if (_activating) return;
    NSString *card = [self sanitizedCard:_cardField.text];
    if ([self plainCard:card].length < 12) {
        [self showMessage:@"卡密格式不正确，请检查后重新输入" error:YES];
        return;
    }
    _activating = YES;
    _activateButton.enabled = NO;
    [_activateButton setTitle:WQVerbatim(@"验证中") forState:UIControlStateNormal];
    [_spinner startAnimating];
    wq_diag_log(@"native activate tapped, card=%@", card);
    [self submitCard:card fallback:[self alternateCardForCard:card]];
}

- (void)buyTapped
{
    wq_license_open_link(kWQLicensePopupLink);
    [self showMessage:@"正在打开卡密购买通道…" error:NO];
}

- (void)contactTapped
{
    wq_license_open_link(kWQLicensePopupLink);
    [self showMessage:@"客服已上线，请稍候…" error:NO];
}

- (void)quitTapped
{
    [NSUserDefaults.standardUserDefaults synchronize];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
    UIApplication *app = UIApplication.sharedApplication;
    SEL terminate = NSSelectorFromString(@"terminate");
    if ([app respondsToSelector:terminate]) {
        [app performSelector:terminate];
        return;
    }
    SEL suspend = NSSelectorFromString(@"suspend");
    if ([app respondsToSelector:suspend]) {
        [app performSelector:suspend];
    }
#pragma clang diagnostic pop
}

@end

static void wq_license_present_default_auth(UIViewController *host, WQLicenseInfo *info)
{
    WQLicenseAuthViewController *vc = [[WQLicenseAuthViewController alloc] initWithInfo:info];
    [host presentViewController:vc animated:YES completion:nil];
}

void wq_license_present_auth(UIViewController *host)
{
    // 后台 / 窗口未就绪时 present 会崩溃；心跳失效通知可能在任意时刻到达。
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    UIViewController *h = host ?: wq_license_top_view_controller();
    // 已经有一个激活窗（原生或 DIY）在展示时不重复 present，避免 "presentation in progress" 崩溃。
    if ([h isKindOfClass:NSClassFromString(@"WQLicenseAuthViewController")] ||
        [h isKindOfClass:NSClassFromString(@"WQLicenseDIYViewController")]) return;
    if (!h || !h.isViewLoaded || !h.view.window || h.presentedViewController) return;
    WQLicenseInfo *info = [WQLicense shared].info ?: [WQLicenseInfo new];
    NSDictionary *diy = [info.popupDiy isKindOfClass:NSDictionary.class] ? info.popupDiy : nil;
    NSString *html = wq_license_msg_string(diy[@"html_code"]);
    // 文档：status==1 && html_code 非空时渲染服务器下发的 HTML；否则默认弹窗兜底。
    if (diy && [wq_license_msg_string(diy[@"status"]) integerValue] == 1 && html.length) {
        NSString *title = wq_license_msg_string(diy[@"title"]);
        WQLicenseDIYViewController *vc = [[WQLicenseDIYViewController alloc] initWithHTML:html info:info title:title];
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
        // 文档：data-display="fullscreen" 全屏授权页 / "modal" 居中弹窗。
        BOOL fullscreen = [html rangeOfString:@"data-display=[\"']fullscreen[\"']" options:NSRegularExpressionSearch].location != NSNotFound;
        nav.modalPresentationStyle = fullscreen ? UIModalPresentationFullScreen : UIModalPresentationFormSheet;
        nav.modalInPresentation = YES;
        [h presentViewController:nav animated:YES completion:nil];
    } else {
        wq_license_present_default_auth(h, info);
    }
}

BOOL wq_license_gate(UIViewController *host, void (^action)(void))
{
    if ([WQLicense shared].authorized) {
        if (action) action();
        return YES;
    }
    wq_license_pending_action = [action copy];
    wq_license_present_auth(host);
    return NO;
}

static BOOL wq_license_bootstrapped = NO;

// 到期强制弹窗：心跳判定失效时可能面板上正显示其它 alert，不能硬 present。
// 最多重试几次，直到顶层没有其它弹窗为止，确保用户一定被挡在激活窗。
static void wq_license_force_auth(NSInteger attempt)
{
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    UIViewController *top = wq_license_top_view_controller();
    if (top && !top.presentedViewController) {
        wq_license_present_auth(nil);
        return;
    }
    if (attempt < 8) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            wq_license_force_auth(attempt + 1);
        });
    }
}

void wq_license_bootstrap(void)
{
    if (wq_license_bootstrapped) return;
    wq_license_bootstrapped = YES;

    // 心跳判定到期/冻结：立刻强制弹出激活窗（无论用户当时在哪个页面）。
    [NSNotificationCenter.defaultCenter addObserverForName:WQLicenseDidExpireNotification
        object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *__unused note) {
        wq_license_force_auth(0);
    }];

    // 回到前台：NSTimer 在后台被挂起，补一次权威校验，到期会触发上面的通知。
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification
        object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *__unused note) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [[WQLicense shared] recheckNow];
        });
    }];

    [[WQLicense shared] refreshWithCompletion:^(WQLicenseInfo *__unused info, NSString *error) {
        if (error || [WQLicense shared].authorized) return;
        // 面板已经盖在页面上，授权弹窗紧随其后出现，不再额外延后。
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            wq_license_present_auth(nil);
        });
    }];
}
