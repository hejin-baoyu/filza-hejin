//
//  HJNewUI.m
//  禾锦助手 — 新版原生 UIKit 界面
//
//  对标 UI 设计原型 index.html（定稿）的视觉与交互：
//   · 打开即功能页，无首页、无底部 tabbar，右上角激活
//   · 10 项设置卡片，单列通栏一条一行，iPad 横竖屏自适应
//   · 三类交互弹层：选项 / 紧凑滑块(1.0-3.0) / 数值输入+确认
//   · 激活后右上角“激活”左侧显示“到期时间：YYYY-MM-DD HH:mm”
//   · 深色玻璃卡片 + 青蓝发光描边 + 彩色矢量图标
//
//  样式与交互全部在此；超广角、亮度两项已直接写入游戏存档（其余项保留样式交互）。
//

#import "HJNewUI.h"
#import "WQLicense.h"
#import "WQLicenseUI.h"
#import <objc/runtime.h>
#import <stdio.h>
#import <math.h>

#pragma mark - 主题色

#define HJRGB(r,g,b) [UIColor colorWithRed:(r)/255.0 green:(g)/255.0 blue:(b)/255.0 alpha:1.0]

static UIColor *HJThemeBG(void)      { return HJRGB(7,13,29); }
static UIColor *HJThemeCard(void)    { return [HJRGB(14,26,52) colorWithAlphaComponent:0.82]; }
static UIColor *HJThemeLine(void)    { return [HJRGB(86,180,255) colorWithAlphaComponent:0.28]; }
static UIColor *HJThemeInk(void)     { return HJRGB(234,244,255); }
static UIColor *HJThemeInk2(void)    { return HJRGB(169,194,232); }
static UIColor *HJThemeInk3(void)    { return HJRGB(111,138,181); }
static UIColor *HJThemeCyan(void)    { return HJRGB(56,225,255); }
static UIColor *HJThemeBlue(void)    { return HJRGB(76,141,255); }

#pragma mark - 矢量图标（纯 CoreGraphics 绘制，无图片资源）

typedef NS_ENUM(NSInteger, HJIconType) {
    HJIconQuality = 0, HJIconStyle, HJIconTeam, HJIconShadow, HJIconWand,
    HJIconWide, HJIconSun, HJIconSpeed, HJIconTarget, HJIconMonitor
};

@interface HJIconView : UIView
@property (nonatomic, assign) HJIconType iconType;
@property (nonatomic, strong) UIColor *iconColor;
- (instancetype)initWithType:(HJIconType)type color:(UIColor *)color;
@end

@implementation HJIconView

- (instancetype)initWithType:(HJIconType)type color:(UIColor *)color
{
    if ((self = [super initWithFrame:CGRectZero])) {
        _iconType = type;
        _iconColor = color;
        self.backgroundColor = UIColor.clearColor;
        self.opaque = NO;
    }
    return self;
}

- (void)drawRect:(CGRect)rect
{
    CGContextRef c = UIGraphicsGetCurrentContext();
    CGFloat s = MIN(CGRectGetWidth(rect), CGRectGetHeight(rect)) / 24.0;
    CGContextTranslateCTM(c, CGRectGetMidX(rect) - 12 * s, CGRectGetMidY(rect) - 12 * s);
    CGContextScaleCTM(c, s, s);

    UIColor *col = self.iconColor ?: HJThemeCyan();
    CGContextSetStrokeColorWithColor(c, col.CGColor);
    CGContextSetFillColorWithColor(c, col.CGColor);
    CGContextSetLineWidth(c, 1.9);
    CGContextSetLineCap(c, kCGLineCapRound);
    CGContextSetLineJoin(c, kCGLineJoinRound);

    switch (self.iconType) {
        case HJIconQuality: { // 宝石
            UIBezierPath *p = [UIBezierPath bezierPath];
            [p moveToPoint:CGPointMake(12, 2.5)]; [p addLineToPoint:CGPointMake(21, 7)];
            [p addLineToPoint:CGPointMake(21, 17)]; [p addLineToPoint:CGPointMake(12, 21.5)];
            [p addLineToPoint:CGPointMake(3, 17)]; [p addLineToPoint:CGPointMake(3, 7)]; [p closePath];
            CGContextAddPath(c, p.CGPath); CGContextStrokePath(c);
            CGContextMoveToPoint(c, 3, 7); CGContextAddLineToPoint(c, 12, 12);
            CGContextAddLineToPoint(c, 21, 7); CGContextMoveToPoint(c, 12, 12);
            CGContextAddLineToPoint(c, 12, 21.5); CGContextStrokePath(c);
            break;
        }
        case HJIconStyle: { // 调色盘
            UIBezierPath *p = [UIBezierPath bezierPath];
            [p moveToPoint:CGPointMake(12, 3)];
            [p addCurveToPoint:CGPointMake(21, 12) controlPoint1:CGPointMake(17, 3) controlPoint2:CGPointMake(21, 7)];
            [p addCurveToPoint:CGPointMake(12, 21) controlPoint1:CGPointMake(21, 17) controlPoint2:CGPointMake(17, 21)];
            [p addCurveToPoint:CGPointMake(3, 12) controlPoint1:CGPointMake(7, 21) controlPoint2:CGPointMake(3, 17)];
            [p addCurveToPoint:CGPointMake(12, 3) controlPoint1:CGPointMake(3, 7) controlPoint2:CGPointMake(7, 3)];
            CGContextAddPath(c, p.CGPath); CGContextStrokePath(c);
            NSArray *dots = @[@[@7.5,@11],@[@10,@7],@[@15,@7.5]];
            for (NSArray *d in dots) CGContextFillEllipseInRect(c, CGRectMake([d[0] floatValue]-1, [d[1] floatValue]-1, 2, 2));
            break;
        }
        case HJIconTeam: { // 双人
            CGContextStrokeEllipseInRect(c, CGRectMake(6, 5, 6, 6));
            CGContextStrokeEllipseInRect(c, CGRectMake(15, 6.5, 4.8, 4.8));
            CGContextMoveToPoint(c, 3, 20); CGContextAddLineToPoint(c, 3, 18);
            CGContextAddCurveToPoint(c, 3, 15.2, 5.2, 14, 9, 14);
            CGContextAddCurveToPoint(c, 12.8, 14, 15, 15.2, 15, 18);
            CGContextAddLineToPoint(c, 15, 20); CGContextStrokePath(c);
            CGContextMoveToPoint(c, 16.5, 14.5);
            CGContextAddCurveToPoint(c, 19.5, 14.5, 21, 16.5, 21, 20);
            CGContextStrokePath(c);
            break;
        }
        case HJIconShadow: { // 阴阳半圆
            CGContextStrokeEllipseInRect(c, CGRectMake(3, 3, 18, 18));
            UIBezierPath *half = [UIBezierPath bezierPath];
            [half moveToPoint:CGPointMake(12, 3)];
            [half addCurveToPoint:CGPointMake(12, 21) controlPoint1:CGPointMake(3, 3) controlPoint2:CGPointMake(3, 21)];
            [half closePath];
            CGContextAddPath(c, half.CGPath); CGContextFillPath(c);
            break;
        }
        case HJIconWand: { // 魔棒
            CGContextMoveToPoint(c, 4, 20); CGContextAddLineToPoint(c, 15, 9); CGContextStrokePath(c);
            CGContextMoveToPoint(c, 13, 4); CGContextAddLineToPoint(c, 13.8, 6.2);
            CGContextAddLineToPoint(c, 16, 7); CGContextAddLineToPoint(c, 13.8, 7.8);
            CGContextAddLineToPoint(c, 13, 10); CGContextAddLineToPoint(c, 12.2, 7.8);
            CGContextAddLineToPoint(c, 10, 7); CGContextAddLineToPoint(c, 12.2, 6.2); CGContextClosePath(c);
            CGContextStrokePath(c);
            CGContextMoveToPoint(c, 19, 13); CGContextAddLineToPoint(c, 19.6, 14.4);
            CGContextAddLineToPoint(c, 21, 15); CGContextAddLineToPoint(c, 19.6, 15.6);
            CGContextAddLineToPoint(c, 19, 17); CGContextAddLineToPoint(c, 18.4, 15.6);
            CGContextAddLineToPoint(c, 17, 15); CGContextAddLineToPoint(c, 18.4, 14.4); CGContextClosePath(c);
            CGContextStrokePath(c);
            break;
        }
        case HJIconWide: { // 取景框
            CGContextMoveToPoint(c, 4, 9); CGContextAddLineToPoint(c, 4, 5);
            CGContextAddLineToPoint(c, 8, 5); CGContextMoveToPoint(c, 15, 4);
            CGContextAddLineToPoint(c, 19, 4); CGContextAddLineToPoint(c, 20, 5);
            CGContextAddLineToPoint(c, 20, 9); CGContextMoveToPoint(c, 20, 15);
            CGContextAddLineToPoint(c, 20, 19); CGContextAddLineToPoint(c, 19, 20);
            CGContextAddLineToPoint(c, 15, 20); CGContextMoveToPoint(c, 9, 20);
            CGContextAddLineToPoint(c, 5, 20); CGContextAddLineToPoint(c, 4, 19);
            CGContextAddLineToPoint(c, 4, 15); CGContextStrokePath(c);
            CGContextMoveToPoint(c, 9, 9); CGContextAddLineToPoint(c, 15, 15); CGContextStrokePath(c);
            break;
        }
        case HJIconSun: { // 太阳
            CGContextStrokeEllipseInRect(c, CGRectMake(8, 8, 8, 8));
            NSArray *rays = @[@[@12,@2,@12,@4],@[@12,@20,@12,@22],@[@2,@12,@4,@12],@[@20,@12,@22,@12],
                              @[@4.9,@4.9,@6.3,@6.3],@[@17.7,@17.7,@19.1,@19.1],
                              @[@4.9,@19.1,@6.3,@17.7],@[@17.7,@6.3,@19.1,@4.9]];
            for (NSArray *r in rays) {
                CGContextMoveToPoint(c, [r[0] floatValue], [r[1] floatValue]);
                CGContextAddLineToPoint(c, [r[2] floatValue], [r[3] floatValue]);
            }
            CGContextStrokePath(c);
            break;
        }
        case HJIconSpeed: { // 速度表
            CGContextMoveToPoint(c, 5, 19); CGContextAddLineToPoint(c, 19, 19);
            CGContextMoveToPoint(c, 7, 19);
            CGContextAddCurveToPoint(c, 7, 11, 17, 11, 17, 19);
            CGContextStrokePath(c);
            CGContextMoveToPoint(c, 12, 15); CGContextAddLineToPoint(c, 15.5, 10.5); CGContextStrokePath(c);
            CGContextFillEllipseInRect(c, CGRectMake(10.8, 13.8, 2.4, 2.4));
            break;
        }
        case HJIconTarget: { // 准星
            CGContextStrokeEllipseInRect(c, CGRectMake(3, 3, 18, 18));
            CGContextStrokeEllipseInRect(c, CGRectMake(7, 7, 10, 10));
            CGContextFillEllipseInRect(c, CGRectMake(10.4, 10.4, 3.2, 3.2));
            break;
        }
        case HJIconMonitor: { // 显示器
            UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(2, 4, 20, 13) cornerRadius:2];
            CGContextAddPath(c, p.CGPath); CGContextStrokePath(c);
            CGContextMoveToPoint(c, 8, 21); CGContextAddLineToPoint(c, 16, 21);
            CGContextMoveToPoint(c, 12, 17); CGContextAddLineToPoint(c, 12, 21); CGContextStrokePath(c);
            break;
        }
    }
}

@end

#pragma mark - 卡片视图

@interface HJNewCardView : UIControl
@property (nonatomic, strong) UILabel *valueLabel;
- (instancetype)initWithTitle:(NSString *)title desc:(NSString *)desc
                        type:(HJIconType)type c1:(UIColor *)c1 c2:(UIColor *)c2
                        hero:(BOOL)hero tag:(NSString *)tag;
@end

@implementation HJNewCardView

- (instancetype)initWithTitle:(NSString *)title desc:(NSString *)desc
                        type:(HJIconType)type c1:(UIColor *)c1 c2:(UIColor *)c2
                        hero:(BOOL)hero tag:(NSString *)tag
{
    if ((self = [super initWithFrame:CGRectZero])) {
        self.backgroundColor = hero
            ? [[HJRGB(87,230,164) colorWithAlphaComponent:0.10] colorWithAlphaComponent:0.95]
            : HJThemeCard();
        self.layer.cornerRadius = 18;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 1;
        self.layer.borderColor = (hero ? [HJRGB(87,230,164) colorWithAlphaComponent:0.55] : HJThemeLine()).CGColor;
        self.layer.shadowColor = (hero ? HJRGB(87,230,164) : HJThemeCyan()).CGColor;
        self.layer.shadowOpacity = hero ? 0.14 : 0.10;
        self.layer.shadowRadius = 12;
        self.layer.shadowOffset = CGSizeMake(0, 6);
        self.clipsToBounds = NO;

        // 左侧彩色光条
        UIView *bar = [[UIView alloc] init];
        bar.translatesAutoresizingMaskIntoConstraints = NO;
        CAGradientLayer *barGrad = [CAGradientLayer layer];
        barGrad.frame = CGRectMake(0, 0, 3, 1);
        barGrad.colors = @[(id)c1.CGColor, (id)c2.CGColor];
        barGrad.startPoint = CGPointMake(0, 0); barGrad.endPoint = CGPointMake(0, 1);
        [bar.layer addSublayer:barGrad];
        [self addSubview:bar];

        // 图标底板
        UIView *iconBox = [[UIView alloc] init];
        iconBox.translatesAutoresizingMaskIntoConstraints = NO;
        iconBox.backgroundColor = [c1 colorWithAlphaComponent:0.14];
        iconBox.layer.cornerRadius = 13;
        iconBox.layer.borderWidth = 1;
        iconBox.layer.borderColor = [c1 colorWithAlphaComponent:0.38].CGColor;
        HJIconView *icon = [[HJIconView alloc] initWithType:type color:c1];
        icon.translatesAutoresizingMaskIntoConstraints = NO;
        [iconBox addSubview:icon];

        // 标题 + 描述
        UILabel *titleLabel = [[UILabel alloc] init];
        titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        titleLabel.text = title;
        titleLabel.font = [UIFont boldSystemFontOfSize:15];
        titleLabel.textColor = HJThemeInk();
        titleLabel.numberOfLines = 1;
        NSMutableAttributedString *titleText = [NSMutableAttributedString new];
        [titleText appendAttributedString:[[NSAttributedString alloc] initWithString:title]];
        if (tag.length) {
            NSMutableAttributedString *tagText = [[NSMutableAttributedString alloc] initWithString:[NSString stringWithFormat:@"  %@", tag]
                attributes:@{NSFontAttributeName:[UIFont boldSystemFontOfSize:9],
                             NSForegroundColorAttributeName:c1}];
            [titleText appendAttributedString:tagText];
        }
        titleLabel.attributedText = titleText;

        UILabel *descLabel = [[UILabel alloc] init];
        descLabel.translatesAutoresizingMaskIntoConstraints = NO;
        descLabel.text = desc;
        descLabel.font = [UIFont systemFontOfSize:11];
        descLabel.textColor = HJThemeInk3();
        descLabel.numberOfLines = 1;
        descLabel.lineBreakMode = NSLineBreakByTruncatingTail;

        UIStackView *textCol = [[UIStackView alloc] initWithArrangedSubviews:@[titleLabel, descLabel]];
        textCol.translatesAutoresizingMaskIntoConstraints = NO;
        textCol.axis = UILayoutConstraintAxisVertical;
        textCol.spacing = 4;
        textCol.alignment = UIStackViewAlignmentLeading;

        // 数值（默认空白）
        UILabel *val = [[UILabel alloc] init];
        val.translatesAutoresizingMaskIntoConstraints = NO;
        val.text = @"";
        val.font = [UIFont boldSystemFontOfSize:13];
        val.textColor = c1;
        val.textAlignment = NSTextAlignmentRight;
        self.valueLabel = val;

        UIImageView *chev = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
        chev.translatesAutoresizingMaskIntoConstraints = NO;
        chev.tintColor = hero ? HJRGB(87,230,164) : HJThemeInk3();
        chev.contentMode = UIViewContentModeScaleAspectFit;

        [self addSubview:iconBox]; [self addSubview:textCol]; [self addSubview:val]; [self addSubview:chev];

        [NSLayoutConstraint activateConstraints:@[
            [bar.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [bar.topAnchor constraintEqualToAnchor:self.topAnchor constant:8],
            [bar.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-8],
            [bar.widthAnchor constraintEqualToConstant:3],

            [iconBox.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
            [iconBox.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [iconBox.widthAnchor constraintEqualToConstant:46],
            [iconBox.heightAnchor constraintEqualToConstant:46],
            [icon.centerXAnchor constraintEqualToAnchor:iconBox.centerXAnchor],
            [icon.centerYAnchor constraintEqualToAnchor:iconBox.centerYAnchor],
            [icon.widthAnchor constraintEqualToConstant:26],
            [icon.heightAnchor constraintEqualToConstant:26],

            [textCol.leadingAnchor constraintEqualToAnchor:iconBox.trailingAnchor constant:12],
            [textCol.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [textCol.trailingAnchor constraintLessThanOrEqualToAnchor:val.leadingAnchor constant:-8],

            [val.trailingAnchor constraintEqualToAnchor:chev.leadingAnchor constant:-8],
            [val.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [val.widthAnchor constraintLessThanOrEqualToConstant:110],

            [chev.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
            [chev.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [chev.widthAnchor constraintEqualToConstant:12],
            [chev.heightAnchor constraintEqualToConstant:18],
        ]];
    }
    return self;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    if (self.hidden || self.alpha <= 0.01 || !self.userInteractionEnabled) return nil;
    if (CGRectContainsPoint(self.bounds, point)) return self;
    return nil;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    for (UIView *sub in self.subviews) {
        for (CALayer *layer in sub.layer.sublayers) {
            if ([layer isKindOfClass:CAGradientLayer.class]) layer.frame = sub.bounds;
        }
    }
}

@end

#pragma mark - 数据模型

@interface HJSettingItem : NSObject
@property (nonatomic, copy) NSString *itemId;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *desc;
@property (nonatomic, assign) HJIconType type;
@property (nonatomic, strong) UIColor *c1;
@property (nonatomic, strong) UIColor *c2;
@property (nonatomic, copy) NSArray<NSString *> *opts;   // 选项弹层
@property (nonatomic, copy) NSString *kind;              // @"opt" / @"range" / @"number"
@property (nonatomic, assign) CGFloat rMin, rMax, rStep; // 滑块
@property (nonatomic, assign) NSInteger nMin, nMax;      // 数值
@property (nonatomic, copy) NSString *tip;               // 输入提示
@property (nonatomic, copy) NSString *note;              // 底部说明
@property (nonatomic, copy) NSString *defaultVal;        // 弹层内默认值（主页仍空白）
@property (nonatomic, copy) NSString *rangeNote;         // 滑块弹层底部注释
@property (nonatomic, assign) BOOL hero;
@property (nonatomic, copy) NSString *tag;
@property (nonatomic, copy) NSString *value;             // 当前值（默认空）
@property (nonatomic, strong) HJNewCardView *card;
@end

@implementation HJSettingItem
@end

#pragma mark - Logo（内嵌透明白色 PNG，无需额外资源文件）

static UIImage *HJLogoImage(void)
{
    static UIImage *logo = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *b64 = 
        @"iVBORw0KGgoAAAANSUhEUgAAAlgAAADICAYAAAA0n5+2AAAgAElEQVR4nO3dB9hkVZUu4G91orttotAkQaKEIbdINIBkREQBBcTx"
        @"KoKOjmEcBwyDKI6Xq17T6FVRVARaEZAgTWwJkkMTJAhCNxma2DTdhKbDus/Gr5zip6pOqH2qTvje56mH3/avU7tO1V+1ztprrw0R"
        @"ERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERER"
        @"ERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERERER"
        @"ERERERERERERERERERERERERERERERERERERERERERERERERERERKRdLOxp3H/bAXw9gLQCrAhgHYDGAJwE8AOAJAAuHPcCGGQVg"
        @"LIBFfC1EREQaxax7GDWmAidiZQBvAzAFwLoAlgYwOsR8AOYDmA3gNgBXALi9BONtiuUAbAdgfQD3AJjW9BMiIiLSUuYAK3yBrwdg"
        @"TwDvAbBVj999GMB5AM5nkPUggJcHONYmWhbAOwEcCOBeAJMA3MKM4ktlOx+9rjKqzt0nMqsbvI6ZxZE/T2r7e2//uXXBEizDzOTI"
        @"n5dty3a3/7xc26l7yswOK+JUunt4Hndz3DHsbWZXFTHWhOdxCIAfRzrch83srEjHKh13D++/5QGswP+239r/7Q4z+3qn8bv7iQDe"
        @"mOO5fTnp/eHum/Kivl9TzexfBnX+3f0B/g334zYze+uAxrssv1P6Nc3MDuljHLnuV9YAK3yQ7grgcADv4Ae995jSXB3ARwDsBeBM"
        @"AL8CcPOAx9w0izktG16T8Me2AYA/8txfU6Vz4e7W9qEzisHFyJ9HMxgZ+fOYti/+9p/HMsABg5+JHX5eCsCEDj+P523kzxN4H/AY"
        @"reCpDG4tcAwf5N94DCFQu3pI5+vQCF9u4AXM9AjHKZS7T+oRGHUKnNpvo1OO7ewe/988AG/P8RwPAJAUgI+O9FpOTPE7MS0bYdxL"
        @"p/idWCzSeX5dit+JrowB1g4APsD/bphyjMbfewMzKhsBuBjAhQV/8DfdEp77EIisAmA/ABsDuIQZxWvLen4YVC0pwVAkWcwr/J+Y"
        @"2cALSt19BWZ8YzjPzOYP4Tmsx7/vVoCUFCQN+wIglC18Msf93gXgswWMRxqmTAFWyIC8GcD7OC04PsV9OlmZtxBkbcov+isBPFTs"
        @"8BvJRwQpK/K2Mc//ecxm3c3fLY3wJVuChRuSwN13BLBZpPP0AoATh3TO94v4eXtqpONk9SkAnxnSY+dxKYAX2zLDaa3r7huY2d2V"
        @"eaZSSsMOsIxTHiG4+jCzT6tFOvbqnFrYHsAJAM5gkLVAq96i6TZlG65e9+f07u8AnMwga57OfSnM5SAW8zUBaxZf4M8v8u8EXEiy"
        @"iD/PbQuqn+O/hWni57nYpAh5MhDd/NbMns1yB3ffBMA3Ijz2FhGO0fIRdz840rE+Z2b3RTpWUcJ78xkAc9purf/dtRzBzF5y9z8x"
        @"I5XVXvzMEsmtDAHWexlcbcmUc2xrcophZwDn8Orv8eE+7VpwfkH3SgOF1hoHAdiW6fqQPSj7h3mSF9sWULQHjK0v7qxBS4yMwAwA"
        @"rQLzBXws8LH/MVYzq1Rw6+4rM6MdS54C85CR3TfuM+vb7hGPdcyQnkNaD5jZWn3cf1rOACvc53v9DV2abpgBVpgO3APAuwFsXeDj"
        @"jGE2q3Vbl6sNb2L/LMkvaY7NGGSF22TWyF3IgGBWCc77Tvzvc8zKeFt2ZxEDoWCBmb3Y5Rh9cfcYAdZ8M7uliPEN2cci1vFcZ2Za"
        @"+NKfhfzMbGWPnuHtqbaf22/nsG/hMJ2X87Hf6u5Lm9m8FL8r0tGgA6xR/LLdHMAhzG4sleJ+sWzI25b84w/p45lt0x2S/fVMK2QS"
        @"P8op27O54vBuflAPpdjczC4bxuNKMncPn01HRDxV49391yl+74dmdpNeotcysy8A+ELa33f3obfKMbMH3f021uNmMZYr2f8w3GdQ"
        @"Te4eAtuNIww+y3dML7u5+/2RjnUtF+IlGnSAFVaaHczgaoO23j2DFLIU2zDI2g3AL5hGfn4IY6kya7tlERqT/iuzR7/hB1hR9TtS"
        @"Xfsw4xnL5rwlOYvZ7Vj+XHDLmG35eSbdTcsRYIHThAqw8gm11Hl6kBVlQsTxpA7UBhVgTeTKwPdyavBNA3rcToyB3Th2iF+OfZym"
        @"MaOlLXfS8bZptSzG8LY1e0xtzzT+tLbpOZGYxe3DdKaZfb+ox3f3YxRgJQqfL0fluN+eoZ3LMNp6SD0UHWCNZzf2nZhS275kZ20p"
        @"ftFvzYzammzp8GBb/Y10188Hzyi2ctiI07ZrALiMVwdahNBg7r5hxJ5RIlezFGH5jGdiFe4gMqPxZ1ByKSrAMna63Y7d2Pdq64hd"
        @"Vrsyu3YugNO5DcJcNaPsKdb+M1OYwg9TM1NZo/VIzgyZVN8nIj6DmzlNl9ZMvX/qJayedfcL09bNjLC3Aqxcjo7UFWBipO2lwufA"
        @"DyMcB1lKWooKsFZjD6rQ12rtCgRXLcvzD2oKm9RNHeK2GlUQM/gZx15BK3N7i9+zHkZ7SjYI9x38cMRn/O9mdknTz6u8UoKQN8Dq"
        @"uNdhGbE/2v/rMbQY285s6u7d+sm9y8yuNLOwiKxv7r5cpADrQTNLs8ilo7LsRbgcpwF3Z++YMhW5pdXaAmINLjHehPtS3VGN4Vfa"
        @"eAbka/Pcb8hAd0ZbPymptw9GvCC7i+8fkfOZEc+6Km1rd59sZlVp6TMuUhDVy6gej1HW/Y2HItbJGMvgah82PNyuYuehk6VZlL8T"
        @"m5OGbNZf2URyQfbDSUbbt91O4P6Gc9sadEo9VX7fQSkfM3va3a/NUQdsLHHJnf2Q5orVYyJkHP4TwNfY/qBOlmW/rh8A+DQzWjI4"
        @"b+X76t84fSg1VcC+g/pSlHZ5m47upbMoecTIYL2TDQHDvnMr1fBVaKVDt+SKyJWZzbqNHYulWBO50jDU5jwK4DR14K+tmK0ZTjYz"
        @"NRCWdtNy7isZmlSONbMqtPC5oG2Hik7O5WdpP2a2bc01Uh13lMitnwAr3HdHZnXePeTnUbQwLfUYv9gXswh7WxbAhzqPJ+v99Eth"
        @"TRY/z+aHhKZpa6SAfQd7FfpKA4XtpNz9EW6ZlkW4wN6BbWRKzcxm91rl5u4xSizmaxeMdPJOEY7lnn7/ylUWdXc3pwjfD+BLLMY+"
        @"FsB/s05ruQacgzLYipnSmB2+pRxi7jt4tZndqtdVOsg7TdiE7zmJLG+AFb7gjgSwM/td1VXohfVfAD4P4LdMjT7L1gFj2bvpcwC+"
        @"y6vviXqDFiq8X9eq6OpU6aKAfQeVvZJupuU8MwqwJLM8U4Shzmo/AAcAmFTDUx7qNu4BcD2ACzkN2D4FOK5tJdsodoDfgNv/bMjt"
        @"dm7T3oaFeV2OjsxSbjH3HXySdXplcbC7b1HgWIo89ivcfb2cn/Ux9podl/b8hSnAFL82nRfIWce2kbuvZWaxNgyWBsgTYG3Phm3j"
        @"a3R6lvCP7ilmrf7AYsFO2+WM6pK124HnJvz359xx++maN8qM1ck9i8Xqrl87MYvbTzCzMv3NtbbiqrJfsO50GFbNsFl24ueRmT3v"
        @"7t/lwpms1smy0a9IlgCr9ebdiq0K6tRQ7CUAf2T38Ju4OrDbXoSLegRNxrYC67M56cm8YpJ41NeoRiLvOxgC7582/ZxKb2b2RZ0i"
        @"GYQsQdIYBldh5/YJNXl1HuMU4NXc5PnGFNmRpC/4SWznsDqnPcK2O5dzylGZlzh0HuvjYfbRi2GRmT3c9BMqIuWQJcAazw2RN6z4"
        @"a7eQU4Fhue7FrNdIm4IGs1RppsYm8Mo8tLI4k9mx6zlt+FIf4286V4BVH2Y2v0e2uA5uAHBngc8j1CdtXuPzJ1JZWQKsCZyDXrHi"
        @"L/csAKewgP2vOYKdrF/w47gv43achjyRmTLJxzVNKBUy1cy+X9Rw3f2YogMsM3tHnvu5+/0RVvw+YGZr5Xz8yTlXdj+jJrUSQ5YA"
        @"K0x7bVzhVgR/4VTddHabfXBAj2sMTsMHzYGsXwsb0J4NQL16BsTd9wfwnZo+vW35ZVY2F5nZ4VnH5Hm3ru/f2Wb2nhKeR8nny2yE"
        @"ndWP2ONR+uDuV0ZYHRxrO7/dIn1Gng7g39P+cpYAawPWFQ1j5VheL3LVxwwGNRex5qNfec/BZN42Z93J2WzpcJ+mvQo3qcb9s5Yq"
        @"6XObXIIxSHNdkDPA2lPvmSjeUKLPpQmRxpJpBi9LgPX6ijQVbU3hzWNgdRKAcwDMiXT8tDVYvSzPbV/CnlGncsryTo5bgZaISP8u"
        @"55ZaS2U80rruvo6ZzdJrIP3Ikn4bU5Hs1SJuhxDSeP/BfetiBVeIXGQd9tc7lNvwfJ7bD4mISJ/M7AX2NcxjD51/6VfWNg1lDrCe"
        @"4GrA6zgdeHWBTT5jnQdjI71VOWW4EacxrxxgjVhTXMIdCMrmzAjjuQPAV0r43B7Leb+duvz7uezk34+w3dVhXe7/VJ/HlvI5H8Au"
        @"OUa1h7Zc6tvhJanZ3pEJjBi6bqTdSZYAq6zTg/PZcuEC7hd4XcGPF2OKsJMwP/zPbFT6a9Zn3c/np2nDPpnZg2UMWiPVcz9lZmfF"
        @"OFAZdNup390XRRje/G7Hl964UKTXljmX8O+sTC7KOZad3H1cyXYFqBQzy3vuo3L390U83u+y/HLVu7EvZuuDU9hjal4JxtSvNVmY"
        @"Ga7ifwXgrJo8LxGptrAF2HI9nsE7y3YRY2a3u/sjXKCVxSRufaZgvMLcfULEmYs72IEgtSoHWPeyeec53N5mYQnGFMMYrlQIAday"
        @"vJ3ETajV/0lEhiWpZresmfbQ8/AjOe63hwKsyts3QllBy0lZ7xCrx8QgOesowtXUtzklWJfgaqSwNdER7KBfl+2JRKSalkkY9dyS"
        @"PqsLct5v98jjkME7ONIjhrhjatY7VTGD9TiAb3GLm7L+QccUGrwewML3F+rztMrL3b/EDvz9uKVsdVHufliExn+PmNnPIw1JKsLd"
        @"09TgljXDPp3ZtawJhS3cfRUzy1TYLK+8Xz4OYJWIp+JkM7s3yx3cfYWIq0FDy4+Hst6pagHW46xLujBy64UyG88tipbPuoJBsnP3"
        @"EID8V4RTd1QJT39YQPGhPo/xnLufYGZaeJHOfu6ea6uXlLYd0PNYOsXvPDuAcWRmZnPc/TpuV5bVbgB+U8bnVXLhe+urEYcY9kD+"
        @"QMb7hEUZYyM9fubpQVQswHqegdUvw/5UJRjPII3XFOHA5PkQ7uTaEj636yMEWGGa6E0A7oo0prp7G29Vl+aLqsw1ohfm/NveXQFW"
        @"Lj8D8G8A1oh0vAPd/etmlmXj9FjTg2G/4jPy3LFKNVg3cx+gTGnCmljABqpSvLdEeIQlJd3QO9aY3hzpOFIdaQqFy1yykbsOy92r"
        @"WKs8VGYWtqn7ZsQxhNZIR6f9Zc5ExLqw+WPe93aWN84wm4w6+0JdPsQxDNOLvEnxYky53G5mz5fwtbolUqAeIwiVahmfYrSLS/yM"
        @"wsXFMznu93ouNpLsfpmnbqmHkMXaOOXvHhQxZsk1PYiKTBGG9NxfAVzFVgVN9HKNV0qWhruHv4cpEcZTxunBcFW5wN1vjfAct440"
        @"pCoIdY8nRhrnxpHO3VURM/lpg47EAMvMStuvz8wWu3sodj8wx933KGlGutRCk1Z3D/WsP400zhAwHcmG3EliTQ8+3Uf2sxIB1lPM"
        @"XjV565gl6oH1KkWdi00j1bpdH+EYRbkxQoAVVleNMbPaT1ub2V3cmL1v7v7ZSAHWL8zs1zHGlEHilifufnzYhcLMrh7w2NK6IGeA"
        @"FeqwvjGcIVfeCQC+EHGf3UPc/dheKwrdPRTEbxHp8U41s4V5d9yowtzy02z21tR9wpypd63aKl6sFVnXlPg53hDhGOMZjEpzpGlb"
        @"8rGQXXP3v7HVSZppxUG6MOdjbefuy+q9nh0vwmIGp6NT7Lt6SMTHO7mfO1chwArbHNzJQu8mWsK6mTLXN9TFNhGex7ySr7CLEWBB"
        @"he6N02sPwpHWZ6uTlct0kszsUQC35bjraG4DJF2EPmnuvpW7b9bhN05mc/BYPuju6/U4VqzpwZlm1tfFctkDrJf4wjSl51UvmiIs"
        @"XowA6/qS94i6I1LDWhW6N0vV961tyZvFitWwshbcfaK77+zuR7v7heyBNgPAe0c+P2axjon4vLtmsdx9W/aNjKGv7BUqEGA9yp5X"
        @"TQ4uFrIHmKYIC+TuYRPbDSI8Qpnrr14p9s26YWkXymA1S9I2OfN4QVx22janfxtzwdmfAHyNzViTMpxTuVgtlm5ZrFjZKzQhwHqS"
        @"U4RNDrBmc1VaFT68quwtkZb1lrn+quW6CMfYlDvVSzMkfVeEDfcnc0HAxSW+IMy75dia7r5RAeOporHMIqXGrP7XIz7X12SxuJ1T"
        @"nkUMnVybdWueTsqe9p1f1u0XBuQlXnFN0z6EhYs15VXqDBbFWHI+mit1qhBQ5uLuK2asPUqyQqTjrBh5+53nzCypXcNyCf//QrZp"
        @"CC0tTnT3VZkpnRxxnH1jq5JLAeyd41i7R87C1FGvlcW/Z7PQWIFqyGJ9oy0QemfEur++s1eoQIC1uIHZK2dgFYLLsNz5VAB/K8G4"
        @"6i7GFjn3m9njFThPsQrdt65zgAXgOyl77gzat3mL5QcAPptwrKSMxasa65rZY+5e1ubIR3NXkKxiFmrXxT3MCr5yM7Ou31Uhi8XV"
        @"pWdGeu6tLFarjUqs6cFF/N7tW9kDrFEV284nhhBcXQHgIgDnA7iv+k+pEmJksGJMvQ3CvcwMJ2UlkqjQvTmSNnt+uaAzsSL7h51i"
        @"Zk/GOKCZ3cQpzdrjtFlY2bcDgB0jZWQfA/ApBlRPZLzv2cxsxupTFbJYoYA+XNjuF+mY55tZlLZQZQ+wbMhb9HTiBWTVFnCvxdv5"
        @"h38Hs1azIz+OdODuoQneihHOTSUCLDNzdw/ThLv0eSgVujdH0mbPRZUwhD0Qvxcydu5+Pqcgzw1TfU19IXoJq/u4GnpHBlXbpwiO"
        @"s3rCzP6Q54787Pla5CzWUQCmp1iIkVaU6UHUaOntoMUIsF5gEf8zDKqmc0qwyR3rhyVGewaUdYucLm6IEGC9KTRgNLMyb/IrcSRt"
        @"9lx0wBO+q/bh7Rl3P5Vd46tQ85iau4cM0+oAVuXt9Wb2owyHmFuB7/Wz2dIhxrZkwUeYpYvhOW7uHIUCrOGYz2zHBQyqblcrhqGK"
        @"EWAtYhayKmIUuhs/JC+p0PMelEeYRWgXvgj+M8Ljf6FDDdFfCshUtFsq4f8fZL1VWCzwiXBz97sBfMDMYrQeGYbQS+oyBlOrdwhk"
        @"Q8CUJcAq/Xc6s1hfYQlMDGMj1dAGZ5hZtPeyAqzBuoGrzG7gNOCjzGJpI+fhihFg3WJmVWqlEWs68y0xAix335S1h73E2K4ktJfo"
        @"tTL5EDObFuFxFpnZ/e3/4O5pN1ZO8lSHYxd9cZbUkqOo9/6ShDrc0LturUi93YZhDd6K9hQL0fdKue1RoczsAne/LuLsQSwnxTyY"
        @"AqzsRmXoAfIyG6U+zC0aruJ0YKyd8KVP7h6uzLeMcB6rUuD+CjN7xN0fj7CsOVaaf3SkACrJqITHSao1aqphBVgPAXgHgA8BOBRA"
        @"ry1SonD3kCFbBcBq/O/q/O+qbf+2WtHj6NO9bav7ruKm5eDFxdADLDomYhYrhvA9fXnMAyrAyi4pwFrIW+gJcytXA17O6SPtJ1g+"
        @"W0T6wKlS/VXL9axp6UfZrkClGEObImS27uvufiyLtkPrjPdnKWp29zCdvVJbcLQaLy5WbwuiVua/Jz3XQVjI1XpZW/Tsz9V9pW8X"
        @"wyzWnwG8rQTDCabG3uZMAVZ2ixIKOm9jQNWqrXqawZaCq3KKFSBUsdj2hggB1hruPjnHcm2plmEXub9Su8NZgKvc/dMA3sPM1iuf"
        @"rdyHbrMuQdTKJf2++yu3kZnNDEooG5md9+/JzM6IP8RCfRXApSUZS9TpQSjAymVUhw+bu5iSbfVXuZNN6VS0Xn7bRhjhM70a7JVY"
        @"zIaj/dYt3Zeij80pACb2+TghG/K5Hv9/paZ6B2hYbRo6Yr3j73hrCcv19x3weelX2Bz+GxUbczRmdpm7h4TE24c8lFvN7PbYB1WA"
        @"lZ1xFeDjrDu4kzu0X1PRLEbTxWiWWdXXPcZKQsQIsNjq4axev+PuMRaDzDWzno8jHSVNxxXVaHSYXuI0XSu7NJsZpsfYsDPL6j7p"
        @"7oclCLCi9b5qV4VGo2WzkFe5xwO4m1mAR/jv1vCNqSuFe82tG2HMlcx6hG7F7h4yR2v3eaitIw1JyitpR43nyzz4EV4cETA92vbz"
        @"bH6eP2ZmXVebunusTuQSb4Pmfvy+iIMqg5Wdc0lwWB04h31KpJqa2GB0pBsUYEkKiZs9l+AkzuNFb3ug9HgrYOLtETObX4Kxyt8D"
        @"1a25YGHYwuKA78YegwKsfOYqsKqFGPVXqPjU8I0RriBXcvc1zUy7ENRXUgZr6EGLmR067DFIZv+3JKfsGHf/bdikPOZBm7aRski7"
        @"GBmsv5lZrAaSwxArOFS7hnpLqsFa1PQTJNm4+7sBvLUkpy3sgvCd2AdVgCWNxL44TS5wb7kpUt1grIajUk5Jsx3z9LpJWu4e3k/f"
        @"KtkJO9jdoxbbK8CSptogUufwKtdfhWmVeezF068YwaqUV1IfLPX5kywO42dw2fyYwV8UCrDKbQxTl8uoXi66WPVXdeibFKNdwxR3"
        @"1+dJDbl7mp0Onmv6eZJ03H0St8kpo38C8OlY49IHYrmFTsTv4x5cqzT9ZEQWo2boJW6HVHUxpjnDRcCbanAu5LXSNHdVU2VJ6z8i"
        @"7IFapFDwHmV8ZQ+wmthTKmSsdmIU/U0Anwk7/AN4QwnGVicxprRuNrMyLE/vV6yGo28e3lOQAiVt9AytqpY03D1smP35yCfri5GP"
        @"F76Dvx3jQJp2Kodw9b8ib+GLf3cA2wF4PUf3ZMoPOUnB3cMV+eYRzlWl66/a3MJVYP1+HrylqI7IMlRpNj9Wg2VJ49gI2121O9fM"
        @"jnP39QB8NOJxD3X3483syn4OogBr+EJQtQOAvfgFtR6Dqfbs4mO6QoxqKwCjIxywFvvWmdkCd781wkpANRytp6QCd/Tqei6Cv1/Y"
        @"bgLgwxFPxmJON4L7UL4XwPIRjx8K3qeYWe4WJAqwhmM0a4BCD5AtuZpidWasOk3blvXqsKpXrSpwf60bIwRYW4QVOP18IEkpJW30"
        @"LJLGcZEubFtOMLNXVkBz268juYVdLJsB+BfulZiLAqzBCSsn1gLwRgAb80t+GwZWSUaVdF/GqopR4P64md1fo3MStsw5os9jjAew"
        @"aahNizQmKYelE0ah7Lr05O47A9g74lkKe19+dcS/ncD2DzFbxhzr7qdyy6XMFGAVx3jlF750VuD0yV7MWsXYYFjyi5HBqlP2Cgyw"
        @"YnizAqzaSco6aAWhdMWmzlGKxtt828xmt/+DmS1x948zGx9rAd8yHPuH8txZbRqKtS1XOPwMwP8GsC8zWDIkXMUSY0Vm3QKsOwC8"
        @"EOE4ajhaP0kNedUDS3o5hHWvsczutoehmYWLu59EfjVCm6Qd89xRGay4xnD6b0MAmzBrtUWEHlamKcJoVH/VgZktdvewmnD7Pg+l"
        @"Vg31k3Qhri7u0pG7hxmcb0Q+O0ebWa/Nxb8M4AAAkyM+5o9Zo5qpvlQBVv9Cl+PlmEoMBeu7cRow9jYACrDiiFF/5TXYg7CT6yIE"
        @"WJu6+wQze7GYIcoQJGWwtA+hdPOpyLM2IdP+q16/YGZz3T302jop4uPmKnjXFGH/QluFwwH8N4Dvhw0jC6ixcvWZiSZGButO7uFX"
        @"NzEajo5m1lbqI+lCXKtG5TXcPdQefyXymTkq5SrlUwBcHvmxj83agV4BVn5LsadHWHr6EQA7c2ubiQ3KDFYq6HP30ZGmsOrSYHSk"
        @"WIXu6odVL5MSnk2v6Rpprq9E2lC/5VIzOzfNL5qZM+MUM/hfJmuxvqYI81mWAdVnGn61XrUAfeM0TRNTqOP0YHAvgGc55d2PuhS6"
        @"X8TzkcczAx7rT/rY7SHpSv90dvvvRk1G5VXcfR1OD8b0hSzHMrM73f17We+X4FD22krV4V0BVj6hgP3jDd/cdhSzdTEbxxVtu0jH"
        @"r2UGK1z1uXuYJtylz0OVudB9PXe/rMO//8jMTm//BzObCmDq4IaWn5nF3o/tH8zsYQAPD+ipSJ/cfcceheVJ2chYwj66MRvUnmJm"
        @"M3Lc72sADoq8l2/qgncFWPmsxsxVzD2VqmZs25RoVYRGrw/0OdaXWGhZV38CsH6fz22cu7/OzJ4v4TkKGcy3d/j3s4YwFpEirNjl"
        @"PT4Q7h5KBN4f8bEW5K3lCp9B7v5ZZmFj2YxNmX+cdDwFWPlMijCNUnUrcKVkjCm3gTCzLwH4UmNfsRTCxqmsKxQRyaNjj6o+/Kif"
        @"XTPM7Ax3vxDA7hHHFDKEpwF4otcvqcg9n9ENXzkTnv+aXH6rIF1EREL26t1sUxTLnEh9tD7JTFgsy6W5ENWXYz7juIqwqZZne4rK"
        @"ZK9K7H9FGNrsFL9TB18s8O8u9pLubo/xuQjHqcoii69z5VU/ytol/pFIr+WdEY4x0m2RxtbNkz3+P4v82LeZWd+LKMxsprvvz++t"
        @"WJyfR10DNwVY+YyvWHF3bKG4f4cqvX/cS9tR4tcxDlLi5xdT7C0wXmUA5/DmWPs0VuT1/mWMg5T0uT7Jvod9K+D5zYw1tm56jPns"
        @"AT5WVqlaPMSkKcJ8mhxcjeFqvK3VXV5ERKQzBVj5NLWregiu1mA39MkKsERERDore4BVxi/wCQPsJVI2xp3Rt1dwJSIi0p1qsLIb"
        @"FbmBWlWEwPJtAA5k/ysRERHpQlOE2S3g3ltNmiYcw5qrT0RoQikiIlJ7CrCyW8wVJE0KsDZiO4GdGuo2WnwAAAuTSURBVN6eQkRE"
        @"JBUFWNmFwOpWANMaEmRN4aad72JPG9VeiYiIJFANVj6hOdxP2WgzBCDLVvFJJAjNRDcH8M/cVyrvTv0iIiKNowArnxcA/BnA86xL"
        @"2r9mvbFCMLUvgMMAbMXGqiIiIpKSAqx8nIXu1wCYB+AmAHsCeEcVn0yblQDswjYMYcXgPzW8qaqIiEguCrD68zKDq7D3010AHgCw"
        @"DYC1Kpb1WYO3XQG8m1mrsrIm1oGZqfRNRMrN3aewvKSTsHHzjCa9hAqw4lgI4BwAVwF4D4APsjZrUqRgwAsoqDcuclgXwAEA9mFg"
        @"VfYeX03tot8I/IDutUv9aWZ2fNPPUxF07iWC4zgL0sl0XsQ3hgKsuJ7mZpe38I10EIDNIjxCEVmbdbkycA8AG3Prmyo0UH2R07NS"
        @"T8v3+IAGP6SlGDr3IhGpTUN8TzENegKAbwL4NYA7IjxKjMzNGNZVhZWBXwbwSQC7c3qwKv2tnmEfsro4si1D2emWyN0v9u4uLsN5"
        @"cvddeoyx15d65fR4nnnV6vxkkfeEFTSWXu/hfh1Z2EmUoVEGqzghCDgVwCXcXibcNuW0YdZMUb9ThGFV4Apsu7A3VwiuPoyT0gfn"
        @"VOyjNQuwRESkhhRgFS9kXE4ZUZ+1bsZHtT6zjTtwk+YdAawIYOlhnpCcQoD1OIBHWCwpUkVHmdn/0SvXl6NGFEsfx5rXQpnZ9F6l"
        @"GswWd60/MrNG1R+JAqxBCFvrPMu6rBAY/IV/hHsBeGOGx8+awVqaAVVoufBWAFuyE3tVjWIH/TuZyRKRZprBYOfvH4zuuuCqhsa9"
        @"TgqwBusB3sLV18NsibA2C8x7yTJFGDJUqwJ4O4D9+N869LJ6CcAVAP5agrHE1OvKu1FLmmlOQjG1vkyLo3Mv/epVL9i4zzMFWMPx"
        @"EIDv8cPsENZnrZIwkjSrCCezvupA9uOaWKOFDLMB3MxFBHXSrWcMmviFZmYzmraUuyx07kXiyhJgNbLBY0GWsN3ATazRuo7Zpnd1"
        @"aVCadO5XYif5PVnIvnbNtreZCyDUN8xSHywREamCLAHWOAVY0S0CcC9v9wO4h9vttFYbtnQKKkJmah0AGwHYjsHVFtU9FT2F+rUT"
        @"ATxW4jHKECS0MJhlZrMGOaoULRUGOp6G6JUFFhmaLAHWQmZepBhX8xYCpY+xdmoSA9vRbUHWGPasCkHY+zgluH6NX5OwavB8rsKU"
        @"PqTo1J1HKDg+KtbBUozxKE5ltfTq8zXL3TMHNAWv9ooy7Rujv9nI55nj3A/LPwIqd//ZIFYQDtIg/k6LeP+kcHhCjVbHcXPVaCVl"
        @"CbBmMuMixbqC2axt2dJhZwBvYJE3mLE6iG/UtRpw9fY7AL8pwTjqIKlTdxkkjTHL+30d3uqoiNcx5rkv0s8YOB/O22uETGL7SsOK"
        @"GcTf6TA+B+r899hRlgDregDXslFlnep7ymY+V8o9wJWGdwNYrW0a8G0Atk5RFF9189ioVVODgxP2mTutw6OVoht8DtO7rIrbpQKB"
        @"Zj8qfdU/wowOGaoQgNzY4z5zaj4VW/TfaVHvn25/j4fXNfDKEmCF+qDfsqB6h5os/S+zF/gHcyXP91sAHApgw5o/78VcKRimBb/F"
        @"950MxqxOV/0F7TwyCNM7NfXk86lzgDWnwtmbkXZlMJX2CzgEV7sOuvZuwIr+Oy3q/ROO2anJ7i4KsP7+xTeNPZbemLFJpuQXpgav"
        @"AfAgfw5tHbaq8fl8mFdoYVrwiRKMZ5jW4V6FSR+ejUq7t7h70pRVGfvuHND2Ws4pSU1TaZnZHHc/kBebSa93K7jSOZVSyBJgOb/g"
        @"z2RrgTBVuBsbW0pxwnl/njVwp3HKcGee+01qdN5DK4Y/AjiXxf4Pl2BMg9Ark7JOAcWudVLF4uZX1Q21BVsz2grgW9mD9qmuUKSc"
        @"tkC+LtmrV4SAyd13TZgWDI5QcBVFrvePuydd6KmTewphVddUftHfzRRuWMW28sBH3yyL2aD0IX4Y38m+WWELnDUq3FB0AacBz+MU"
        @"9C0lGFNZzEpZSzJFS9XLobVfHbNrrQBwnbbXpxVQLz8iQGz/uVPQPb3VBJSrzJqmYzF7m1ntgQHbZYTzflqGwLQRCnz/JAVYjWtR"
        @"0k8n9xm8XQjgQ9zIeBU1JB2I0NX8BACXsi5rf64uHFWhc+8s6A/d2X8K4Bxm6uR/HN+qWTDr/rImbDIrQ8Av9U6ZgE41Yeu0ZSvT"
        @"fPk1KphmK4akACucv4tDpovnvnUuj3P3cM6PV6D1D7oYG5AYW+WEjMPT7FN0AKcOx1bi2VdfaOfwK7Z22IeB1hsq8qwe5djP4pWN"
        @"gitpJBZkz9Kmxa+VMrhqmcIg67S2QHV5Blsh0DrQzDqtvhMpRIwAawE7kc/k9NXtAHbkqreJfR5b26L0toTF763bTNZnbcPWDmU0"
        @"h1sE/ZH1fA+WdJwiMkQZg6uWKV2ygLPqVpsm5RezbseZSTmaafBQrPwk99yT4oUg90cAvgzgJAB/4xRcWYLUsEDiPgCnAzgGwA8U"
        @"XJVOuMp/jaafFBk8dz8yIbg6nre0jqrRFKH+TisiRgZrpPBC/5kF8Luw6/hOOY+lWq7sQhbrO+yf9QFupTMp9oPkcCM/EC/iikER"
        @"kTxCPdUR+J9WHQckHGO6pgZlGIoIsMAmmfexrcA9zGztxu1fpFgvs1HnBeyAHnpo7cWpw2F04L+HCyHO5/tgnl7/oUkqbj0qR++o"
        @"2FmBNL2OpBhVOPf/CK7oCBa491ocULWu9lX4O5UUigqwWp4FcBmAG9hWYF+2FQhNSiekuL/SnvktalvpeQeDrW24f+EgMlpz+Jqf"
        @"zv0EZw/gMatm0Kt5kpZRzyhBB/CeY1Sfo1TyfplW4dy/KhPFRqRJ3d4PZyBWFcP+O1UwFknRAVZLyGidAeAS9m46DMD2A3ps+Xvm"
        @"6C/MYn2U2cQi+2bNZ8bqJwCuYw8vea2kJfkKJnpL/CIa9gCHpHH9hhIuVg4PJUojMl/SXd73j7LPIwwqwHJmVJ5kv6OZ/JIPLR22"
        @"6HE/1WDFsZjd9y/iJtJXMdDdpoDHup5F9ldw0+qFw3jC0gg9P9Br3PeoiY1GezkuxZd7CLJmddqbsoGG1Wi0cRc8gwqw2j3NIvi7"
        @"eNsTwHYA1u7wu65pwqie43TtvVyEsA/baawXYfPu+5glC13+z2b7DhGpITZH7VpcPqhAhh3b07ZyCKvvwv6PWVYfiuQ2jACrJWzk"
        @"ezKAy9kJ/qC22qzWl71VeAuYMpvDWoZWc9gD2Ql+mYyBljNDNZN1VlMZvIlIvSXtkzmoTNGRGX53jqbdZZCGGWC1hI7eP+eUUpi2"
        @"OqStSebElMXwkk8oPD+Fmyu/i9vudMokdmNcIXgi20I8rddBmo5ZlTzTMElTLMIsFM/DyP0cW6bzAvJnI/5dm0HLQJUhwFrMbNYT"
        @"DLZCNmR3AG/n/7ekBGOsqyVs6fAUz3/YemcPfmit2+M5z2c39hAUX8xWEC83/WTWwMV5+hVa20aJDC4ubvh5nJKQ3Slaltdx1xKs"
        @"HM0iTeAamorOYI+s1utwRI16YfX9dxrx+FV7/wxUGQKsdvfydg1XGs7l9jtSvAe4N+DV3Lh7R9ZmTeD7xNmNPbwmt3IPwfO0QlDk"
        @"Nbpt9NyPpmVeZuTsXzWnlaUKdWCsFVPdlQxF6lV6A+7EP5Zf7EtYLK2VaIMTgqmlmH5fg9O1KzFD9RD7ac1mFmuBFiEMRvqLT5Hi"
        @"JWUqM2RLpAHqvJNPr7d62TJYLQsVVA3NIt6eB/BwQ8+BiIhIX8oaYImISHkVMQ0qIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIi"
        @"IiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIi"
        @"IiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIi8ioA/j8rnhBa/tYCsQAAAABJRU5ErkJggg==";
        NSData *data = [[NSData alloc] initWithBase64EncodedString:b64
                            options:NSDataBase64DecodingIgnoreUnknownCharacters];
        logo = [UIImage imageWithData:data];
    });
    return logo;
}

#pragma mark - 滑块数值格式化

// 整数档（超广角）显示原始数字；浮点档（分辨率）保留一位小数。
static NSString *HJRangeText(HJSettingItem *item, CGFloat v)
{
    if (item.rStep >= 1) return [NSString stringWithFormat:@"%ld", (long)lroundf((float)v)];
    return [NSString stringWithFormat:@"%.1f", v];
}

// 超广角档位 0-10：0=关、10=最大，中间 1-9 显示数字（80/90 字样已取消）。
static NSString *HJRangeDisplay(HJSettingItem *item, NSString *text)
{
    if ([item.itemId isEqualToString:@"wide"]) {
        NSInteger v = text.integerValue;
        if (v <= 0) return @"关";
        if (v >= 10) return @"最大";
        return [NSString stringWithFormat:@"%ld", (long)v];
    }
    return text;
}

#pragma mark - 弹层

@class HJNewSheetView;
@protocol HJNewSheetDelegate <NSObject>
- (void)hjSheet:(HJNewSheetView *)sheet didSelectOption:(NSString *)option forItem:(HJSettingItem *)item;
- (void)hjSheet:(HJNewSheetView *)sheet didSetRange:(NSString *)value forItem:(HJSettingItem *)item;
- (void)hjSheet:(HJNewSheetView *)sheet didInput:(NSString *)value forItem:(HJSettingItem *)item;
@end

@interface HJNewSheetView : UIView
@property (nonatomic, weak) id<HJNewSheetDelegate> delegate;
@property (nonatomic, strong) HJSettingItem *item;
- (instancetype)initWithItem:(HJSettingItem *)item delegate:(id<HJNewSheetDelegate>)delegate;
- (void)showInView:(UIView *)host;
- (void)hide;
@end

@implementation HJNewSheetView {
    UIView *_mask;
    UIView *_panel;
    UITextField *_numberField;
    NSLayoutConstraint *_panelBottom;
}

- (instancetype)initWithItem:(HJSettingItem *)item delegate:(id<HJNewSheetDelegate>)delegate
{
    if ((self = [super initWithFrame:CGRectZero])) {
        _item = item;
        _delegate = delegate;
        BOOL compact = [item.kind isEqualToString:@"range"];
        self.backgroundColor = UIColor.clearColor;

        _mask = [[UIView alloc] init];
        _mask.translatesAutoresizingMaskIntoConstraints = NO;
        _mask.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.62];
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(hide)];
        [_mask addGestureRecognizer:tap];
        [self addSubview:_mask];

        _panel = [[UIView alloc] init];
        _panel.translatesAutoresizingMaskIntoConstraints = NO;
        _panel.backgroundColor = [HJRGB(16,30,60) colorWithAlphaComponent:0.98];
        _panel.layer.cornerRadius = compact ? 20 : 24;
        _panel.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
        _panel.layer.borderWidth = 1;
        _panel.layer.borderColor = [HJThemeCyan() colorWithAlphaComponent:0.45].CGColor;
        [self addSubview:_panel];

        UIView *grab = [[UIView alloc] init];
        grab.translatesAutoresizingMaskIntoConstraints = NO;
        grab.backgroundColor = HJThemeInk3();
        grab.layer.cornerRadius = 2;
        grab.alpha = 0.5;
        [_panel addSubview:grab];

        UILabel *title = [[UILabel alloc] init];
        title.translatesAutoresizingMaskIntoConstraints = NO;
        title.text = item.name;
        title.font = [UIFont boldSystemFontOfSize:compact ? 14 : 16];
        title.textColor = HJThemeInk();
        title.textAlignment = NSTextAlignmentCenter;
        [_panel addSubview:title];

        _panelBottom = [_panel.bottomAnchor constraintEqualToAnchor:self.bottomAnchor];
        [NSLayoutConstraint activateConstraints:@[
            [_mask.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_mask.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [_mask.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_mask.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],

            [_panel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
            [_panel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
            _panelBottom,

            [grab.topAnchor constraintEqualToAnchor:_panel.topAnchor constant:(compact ? 8 : 10)],
            [grab.centerXAnchor constraintEqualToAnchor:_panel.centerXAnchor],
            [grab.widthAnchor constraintEqualToConstant:(compact ? 34 : 42)],
            [grab.heightAnchor constraintEqualToConstant:(compact ? 3 : 4)],

            [title.topAnchor constraintEqualToAnchor:_panel.topAnchor constant:(compact ? 18 : 24)],
            [title.centerXAnchor constraintEqualToAnchor:_panel.centerXAnchor],
        ]];

        UIView *content = [self buildContent];
        content.translatesAutoresizingMaskIntoConstraints = NO;
        [_panel addSubview:content];
        [NSLayoutConstraint activateConstraints:@[
            [content.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:(compact ? 10 : 16)],
            [content.leadingAnchor constraintEqualToAnchor:_panel.leadingAnchor constant:(compact ? 20 : 22)],
            [content.trailingAnchor constraintEqualToAnchor:_panel.trailingAnchor constant:(compact ? -20 : -22)],
            [content.bottomAnchor constraintEqualToAnchor:_panel.bottomAnchor constant:(compact ? -18 : -30)],
        ]];

        if ([item.kind isEqualToString:@"number"]) {
            [[NSNotificationCenter defaultCenter] addObserver:self
                selector:@selector(keyboardWillShow:) name:UIKeyboardWillShowNotification object:nil];
            [[NSNotificationCenter defaultCenter] addObserver:self
                selector:@selector(keyboardWillHide:) name:UIKeyboardWillHideNotification object:nil];
            // 点击面板空白处收起键盘
            UITapGestureRecognizer *dismiss = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissKeyboard)];
            dismiss.cancelsTouchesInView = NO;
            [_panel addGestureRecognizer:dismiss];
        }
    }
    return self;
}

- (void)keyboardWillShow:(NSNotification *)note
{
    CGRect kb = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGFloat h = CGRectGetHeight(kb);
    if (h <= 0) return;
    _panelBottom.constant = -(h + 12);
    NSTimeInterval dur = [note.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    [UIView animateWithDuration:(dur > 0 ? dur : 0.25) animations:^{ [self layoutIfNeeded]; }];
}

- (void)keyboardWillHide:(NSNotification *)note
{
    _panelBottom.constant = 0;
    NSTimeInterval dur = [note.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    [UIView animateWithDuration:(dur > 0 ? dur : 0.25) animations:^{ [self layoutIfNeeded]; }];
}

- (void)dismissKeyboard
{
    [self endEditing:YES];
}

- (UIView *)buildContent
{
    HJSettingItem *item = self.item;
    if ([item.kind isEqualToString:@"range"]) {
        UIView *wrap = [[UIView alloc] init];
        NSString *initial = item.value.length ? item.value
            : (item.defaultVal.length ? item.defaultVal : HJRangeText(item, item.rMin));
        NSString *display = HJRangeDisplay(item, initial);
        UILabel *rv = [[UILabel alloc] init];
        rv.translatesAutoresizingMaskIntoConstraints = NO;
        rv.text = display;
        rv.font = [UIFont boldSystemFontOfSize:20];
        rv.textColor = HJThemeCyan();
        rv.textAlignment = NSTextAlignmentCenter;
        UISlider *slider = [[UISlider alloc] init];
        slider.translatesAutoresizingMaskIntoConstraints = NO;
        slider.minimumValue = item.rMin;
        slider.maximumValue = item.rMax;
        // 不用 iOS 16 的 step 属性（部署目标 15.0），在回调里按 0.1 手动取整。
        slider.value = initial.floatValue;
        slider.minimumTrackTintColor = HJThemeCyan();
        slider.maximumTrackTintColor = [UIColor.whiteColor colorWithAlphaComponent:0.14];
        slider.thumbTintColor = HJThemeCyan();
        [slider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
        [slider addTarget:self action:@selector(sliderCommitted:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
        UILabel *minL = [[UILabel alloc] init];
        minL.translatesAutoresizingMaskIntoConstraints = NO;
        minL.text = HJRangeText(item, item.rMin);
        minL.font = [UIFont boldSystemFontOfSize:11];
        minL.textColor = HJThemeInk3();
        UILabel *maxL = [[UILabel alloc] init];
        maxL.translatesAutoresizingMaskIntoConstraints = NO;
        maxL.text = HJRangeText(item, item.rMax);
        maxL.font = [UIFont boldSystemFontOfSize:11];
        maxL.textColor = HJThemeInk3();
        maxL.textAlignment = NSTextAlignmentRight;
        [wrap addSubview:rv]; [wrap addSubview:slider]; [wrap addSubview:minL]; [wrap addSubview:maxL];

        UILabel *noteL = nil;
        if (item.rangeNote.length) {
            noteL = [[UILabel alloc] init];
            noteL.translatesAutoresizingMaskIntoConstraints = NO;
            noteL.text = item.rangeNote;
            noteL.font = [UIFont systemFontOfSize:11];
            noteL.textColor = HJRGB(255,196,83);
            [wrap addSubview:noteL];
        }

        NSMutableArray *cons = [NSMutableArray arrayWithArray:@[
            [rv.topAnchor constraintEqualToAnchor:wrap.topAnchor constant:2],
            [rv.centerXAnchor constraintEqualToAnchor:wrap.centerXAnchor],
            [slider.topAnchor constraintEqualToAnchor:rv.bottomAnchor constant:10],
            [slider.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor],
            [slider.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor],
            [minL.topAnchor constraintEqualToAnchor:slider.bottomAnchor constant:6],
            [minL.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor],
            [maxL.topAnchor constraintEqualToAnchor:minL.topAnchor],
            [maxL.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor],
        ]];
        if (noteL) {
            [cons addObjectsFromArray:@[
                [noteL.topAnchor constraintEqualToAnchor:minL.bottomAnchor constant:10],
                [noteL.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor],
                [noteL.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor],
                [noteL.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
            ]];
        } else {
            [cons addObjectsFromArray:@[
                [minL.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
                [maxL.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
            ]];
        }
        [NSLayoutConstraint activateConstraints:cons];
        objc_setAssociatedObject(slider, "rv", rv, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return wrap;
    }

    if ([item.kind isEqualToString:@"number"]) {
        UIView *wrap = [[UIView alloc] init];
        UIView *contentStack = wrap;
        UILabel *tipL = nil;
        if (item.tip.length) {
            tipL = [[UILabel alloc] init];
            tipL.translatesAutoresizingMaskIntoConstraints = NO;
            tipL.text = item.tip;
            tipL.font = [UIFont systemFontOfSize:12];
            tipL.textColor = HJRGB(255,196,83);
            [contentStack addSubview:tipL];
        }
        UITextField *field = [[UITextField alloc] init];
        field.translatesAutoresizingMaskIntoConstraints = NO;
        field.borderStyle = UITextBorderStyleRoundedRect;
        field.backgroundColor = [HJRGB(4,10,24) colorWithAlphaComponent:0.9];
        field.textColor = HJThemeInk();
        field.font = [UIFont boldSystemFontOfSize:20];
        field.keyboardType = UIKeyboardTypeNumberPad;
        field.textAlignment = NSTextAlignmentCenter;
        field.layer.cornerRadius = 12;
        field.layer.borderWidth = 1;
        field.layer.borderColor = [HJThemeCyan() colorWithAlphaComponent:0.4].CGColor;
        field.placeholder = @"请输入数值";
        field.text = item.value;
        _numberField = field;
        [contentStack addSubview:field];

        UIButton *confirm = [UIButton buttonWithType:UIButtonTypeSystem];
        confirm.translatesAutoresizingMaskIntoConstraints = NO;
        [confirm setTitle:@"确 认" forState:UIControlStateNormal];
        [confirm setTitleColor:HJRGB(4,16,31) forState:UIControlStateNormal];
        confirm.titleLabel.font = [UIFont boldSystemFontOfSize:15];
        confirm.backgroundColor = HJThemeCyan();
        confirm.layer.cornerRadius = 12;
        [confirm addTarget:self action:@selector(confirmTapped:) forControlEvents:UIControlEventTouchUpInside];
        [contentStack addSubview:confirm];

        NSLayoutYAxisAnchor *topAnchor = tipL ? tipL.topAnchor : contentStack.topAnchor;
        if (tipL) {
            [NSLayoutConstraint activateConstraints:@[
                [tipL.topAnchor constraintEqualToAnchor:contentStack.topAnchor],
                [tipL.leadingAnchor constraintEqualToAnchor:contentStack.leadingAnchor],
                [tipL.trailingAnchor constraintEqualToAnchor:contentStack.trailingAnchor],
            ]];
            topAnchor = tipL.bottomAnchor;
        }
        [NSLayoutConstraint activateConstraints:@[
            [field.topAnchor constraintEqualToAnchor:topAnchor constant:12],
            [field.leadingAnchor constraintEqualToAnchor:contentStack.leadingAnchor],
            [field.trailingAnchor constraintEqualToAnchor:contentStack.trailingAnchor],
            [field.heightAnchor constraintEqualToConstant:54],
            [confirm.topAnchor constraintEqualToAnchor:field.bottomAnchor constant:14],
            [confirm.leadingAnchor constraintEqualToAnchor:contentStack.leadingAnchor],
            [confirm.trailingAnchor constraintEqualToAnchor:contentStack.trailingAnchor],
            [confirm.heightAnchor constraintEqualToConstant:48],
            [confirm.bottomAnchor constraintEqualToAnchor:contentStack.bottomAnchor],
        ]];
        return wrap;
    }

    // 默认：选项弹层
    UIView *wrap = [[UIView alloc] init];
    UIStackView *rows = [[UIStackView alloc] init];
    rows.translatesAutoresizingMaskIntoConstraints = NO;
    rows.axis = UILayoutConstraintAxisVertical;
    rows.spacing = 10;
    NSMutableArray<UIButton *> *buttons = [NSMutableArray array];
    for (NSString *opt in item.opts) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.translatesAutoresizingMaskIntoConstraints = NO;
        b.tag = [item.opts indexOfObject:opt];
        [b setTitle:opt forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont boldSystemFontOfSize:14];
        b.layer.cornerRadius = 12;
        b.layer.borderWidth = 1;
        BOOL selected = [opt isEqualToString:item.value];
        b.layer.borderColor = (selected ? HJThemeCyan() : HJThemeLine()).CGColor;
        [b setTitleColor:(selected ? HJThemeCyan() : HJThemeInk2()) forState:UIControlStateNormal];
        b.backgroundColor = selected
            ? [HJThemeCyan() colorWithAlphaComponent:0.18]
            : [UIColor.whiteColor colorWithAlphaComponent:0.04];
        [b addTarget:self action:@selector(optionTapped:) forControlEvents:UIControlEventTouchUpInside];
        [buttons addObject:b];
    }
    // 每行最多 2 个
    NSUInteger i = 0;
    while (i < buttons.count) {
        NSMutableArray *rowBtns = [NSMutableArray array];
        NSUInteger end = MIN(i + 2, buttons.count);
        for (; i < end; i++) [rowBtns addObject:buttons[i]];
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:rowBtns];
        row.axis = UILayoutConstraintAxisHorizontal;
        row.distribution = UIStackViewDistributionFillEqually;
        row.spacing = 10;
        [rows addArrangedSubview:row];
    }
    [wrap addSubview:rows];
    NSMutableArray *cons = [NSMutableArray arrayWithArray:@[
        [rows.topAnchor constraintEqualToAnchor:wrap.topAnchor],
        [rows.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor],
        [rows.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor],
    ]];
    if (item.note.length) {
        UILabel *note = [[UILabel alloc] init];
        note.translatesAutoresizingMaskIntoConstraints = NO;
        note.text = item.note;
        note.font = [UIFont systemFontOfSize:12];
        note.textColor = HJRGB(255,196,83);
        note.numberOfLines = 0;
        [wrap addSubview:note];
        [cons addObjectsFromArray:@[
            [note.topAnchor constraintEqualToAnchor:rows.bottomAnchor constant:14],
            [note.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor],
            [note.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor],
            [note.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
        ]];
    } else {
        [cons addObject:[rows.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor]];
    }
    [NSLayoutConstraint activateConstraints:cons];
    return wrap;
}

- (void)optionTapped:(UIButton *)sender
{
    NSString *opt = self.item.opts[sender.tag];
    if ([self.delegate respondsToSelector:@selector(hjSheet:didSelectOption:forItem:)])
        [self.delegate hjSheet:self didSelectOption:opt forItem:self.item];
    [self hide];
}

- (void)sliderChanged:(UISlider *)slider
{
    // 按 0.1 步长取整，兼容 iOS 15（不依赖 UISlider.step）。
    CGFloat stepped = roundf(slider.value / (CGFloat)self.item.rStep) * (CGFloat)self.item.rStep;
    if (stepped < self.item.rMin) stepped = self.item.rMin;
    if (stepped > self.item.rMax) stepped = self.item.rMax;
    slider.value = stepped;
    NSString *v = HJRangeText(self.item, stepped);
    UILabel *rv = objc_getAssociatedObject(slider, "rv");
    rv.text = HJRangeDisplay(self.item, v);
    // 拖动中只更新显示；松手时由 sliderCommitted 统一提交，避免频繁写存档。
}

- (void)sliderCommitted:(UISlider *)slider
{
    CGFloat stepped = roundf(slider.value / (CGFloat)self.item.rStep) * (CGFloat)self.item.rStep;
    if (stepped < self.item.rMin) stepped = self.item.rMin;
    if (stepped > self.item.rMax) stepped = self.item.rMax;
    NSString *v = HJRangeText(self.item, stepped);
    if ([self.delegate respondsToSelector:@selector(hjSheet:didSetRange:forItem:)])
        [self.delegate hjSheet:self didSetRange:v forItem:self.item];
}

- (void)confirmTapped:(UIButton *)sender
{
    (void)sender;
    NSString *raw = _numberField.text ?: @"";
    NSInteger val = raw.integerValue;
    if (val < self.item.nMin) val = self.item.nMin;
    if (val > self.item.nMax) val = self.item.nMax;
    NSString *v = [NSString stringWithFormat:@"%ld", (long)val];
    if ([self.delegate respondsToSelector:@selector(hjSheet:didInput:forItem:)])
        [self.delegate hjSheet:self didInput:v forItem:self.item];
    [self hide];
}

- (void)showInView:(UIView *)host
{
    self.frame = host.bounds;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [host addSubview:self];
    _panel.transform = CGAffineTransformMakeTranslation(0, self.bounds.size.height);
    _mask.alpha = 0;
    [UIView animateWithDuration:0.28 delay:0 usingSpringWithDamping:0.9 initialSpringVelocity:0.2
                        options:UIViewAnimationOptionCurveEaseOut animations:^{
        _panel.transform = CGAffineTransformIdentity;
        _mask.alpha = 1;
    } completion:^(BOOL finished __unused) {
        // 数字输入弹层：自动聚焦输入框弹出键盘，弹层已随键盘上移，不会被遮挡。
        if ([self.item.kind isEqualToString:@"number"]) [_numberField becomeFirstResponder];
    }];
}

- (void)hide
{
    [self endEditing:YES];
    [UIView animateWithDuration:0.24 animations:^{
        _panel.transform = CGAffineTransformMakeTranslation(0, self.bounds.size.height);
        _mask.alpha = 0;
    } completion:^(BOOL finished __unused) {
        [self removeFromSuperview];
    }];
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end

#pragma mark - 主界面

@interface HJNewHomeVC () <HJNewSheetDelegate>
@property (nonatomic, strong) NSArray<HJSettingItem *> *items;
@property (nonatomic, strong) HJNewSheetView *sheet;
@property (nonatomic, strong) UIView *expireBadge;
@property (nonatomic, strong) UILabel *expireLabel;
@end

@implementation HJNewHomeVC

// 画质档位（原型：关闭/流畅120/均衡120/高清120/HDR高清120/超高清120；HDR/超高清暂时均为2）
static NSArray *HJQualityOpts(void)
{
    // 经典画质帧率：去掉极致120；HDR高清120/超高清120 暂时都映射到 2。
    return @[@"关闭", @"流畅120", @"均衡120", @"高清120", @"HDR高清120", @"超高清120"];
}

static NSArray *HJTeamQualityOpts(void)
{
    // 团队画质品质：去掉 120 字样与极致；写 r.UserQualitySettingTA。
    return @[@"流畅", @"均衡", @"高清", @"HDR高清"];
}

- (HJSettingItem *)item:(NSString *)iid name:(NSString *)name desc:(NSString *)desc
                    type:(HJIconType)type c1:(NSString *)c1 c2:(NSString *)c2
{
    HJSettingItem *it = [HJSettingItem new];
    it.itemId = iid; it.name = name; it.desc = desc; it.type = type; it.kind = @"opt";
    it.c1 = [self colorFromHex:c1]; it.c2 = [self colorFromHex:c2];
    return it;
}

- (UIColor *)colorFromHex:(NSString *)hex
{
    unsigned int r=0,g=0,b=0;
    if (hex.length == 6) {
        sscanf([hex UTF8String], "%02x%02x%02x", &r, &g, &b);
    }
    return HJRGB(r,g,b);
}

- (NSArray<HJSettingItem *> *)buildItems
{
    NSMutableArray *arr = [NSMutableArray array];
    NSArray *q = HJQualityOpts();
    HJSettingItem *it;

    // 1 超广角视界（滑块：0=关 → 10=最大，写入存档时映射为 80-90）
    it = [self item:@"wide" name:@"超广角视界" desc:@"自定义超广角数值" type:HJIconWide c1:@"38e1ff" c2:@"4c8dff"];
    it.kind = @"range"; it.rMin = 0; it.rMax = 10; it.rStep = 1;
    it.defaultVal = @"0"; it.rangeNote = @"左滑 0（关）／右滑 10（最大）"; [arr addObject:it];

    // 2 亮度调整
    it = [self item:@"sun" name:@"亮度调整" desc:@"自定义亮度调节" type:HJIconSun c1:@"ffc453" c2:@"ff6ea9"];
    it.kind = @"number"; it.nMin = 0; it.nMax = 9999;
    it.tip = @"提示：建议输入 200 即可（默认最高亮度150）"; [arr addObject:it];

    // 3 经典画质帧率
    it = [self item:@"quality" name:@"经典画质帧率" desc:@"选择画质档位" type:HJIconQuality c1:@"ffc453" c2:@"ff9a4d"];
    it.opts = q; [arr addObject:it];

    // 4 风格
    it = [self item:@"style" name:@"风格" desc:@"选择画面风格" type:HJIconStyle c1:@"ff6ea9" c2:@"a855f7"];
    it.opts = @[@"关闭",@"经典",@"鲜艳",@"写实",@"柔和",@"电影"]; [arr addObject:it];

    // 5 团队画质品质
    it = [self item:@"team" name:@"团队画质品质" desc:@"团队模式画质档位" type:HJIconTeam c1:@"8b6cff" c2:@"4c8dff"];
    it.opts = HJTeamQualityOpts(); [arr addObject:it];

    // 6 抗锯齿
    it = [self item:@"wand" name:@"抗锯齿" desc:@"抗锯齿开关" type:HJIconWand c1:@"ff6ea9" c2:@"ff9a4d"];
    it.opts = @[@"开",@"关"]; [arr addObject:it];

    // 7 阴影
    it = [self item:@"shadow" name:@"阴影" desc:@"阴影开关" type:HJIconShadow c1:@"9aa8d8" c2:@"6f8ab5"];
    it.opts = @[@"开",@"关"]; [arr addObject:it];

    // 8 冲刺灵敏度调整
    it = [self item:@"speed" name:@"冲刺灵敏度调整" desc:@"输入 0 - 9999" type:HJIconSpeed c1:@"ff9a4d" c2:@"ff6ea9"];
    it.kind = @"number"; it.nMin = 0; it.nMax = 9999; it.tip = @"可输入 0 - 9999"; [arr addObject:it];

    // 9 陀螺仪调整
    it = [self item:@"target" name:@"陀螺仪调整" desc:@"输入自定义数值 · 同步全部" type:HJIconTarget c1:@"38e1ff" c2:@"8b6cff"];
    it.kind = @"number"; it.nMin = 0; it.nMax = 99999; it.tip = @"输入自定义数值后点确认"; [arr addObject:it];

    // 10 分辨率调整（主页空白，弹层默认 2.0 + 原分辨率2.0）
    it = [self item:@"monitor" name:@"分辨率调整" desc:@"左右滑动选择 1.0 - 3.0" type:HJIconMonitor c1:@"57e6a4" c2:@"38e1ff"];
    it.kind = @"range"; it.rMin = 1.0; it.rMax = 3.0; it.rStep = 0.1;
    it.defaultVal = @"2.0"; it.rangeNote = @"原分辨率2.0"; [arr addObject:it];

    return arr;
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = HJThemeBG();

    // 顶部渐变光晕
    CAGradientLayer *glow = [CAGradientLayer layer];
    glow.frame = self.view.bounds;
    glow.colors = @[
        (id)[HJThemeCyan() colorWithAlphaComponent:0.07].CGColor,
        (id)[HJThemeBlue() colorWithAlphaComponent:0.04].CGColor,
        (id)UIColor.clearColor.CGColor];
    glow.startPoint = CGPointMake(0.1, 0); glow.endPoint = CGPointMake(0.9, 0.3);
    [self.view.layer insertSublayer:glow atIndex:0];
    objc_setAssociatedObject(self, "glow", glow, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    self.items = [self buildItems];

    // 页头：标题 + 到期时间（激活后显示）+ 激活按钮
    UIView *header = [[UIView alloc] init];
    header.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:header];
    // 左上角：透明白色 logo（按原比例 3:1 缩小显示）
    UIImageView *title = [[UIImageView alloc] initWithImage:HJLogoImage()];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.contentMode = UIViewContentModeScaleAspectFit;

    // 到期时间胶囊：青绿描边 + 半透明底 + 小圆点，比纯文字更精致
    UIView *badge = [[UIView alloc] init];
    badge.translatesAutoresizingMaskIntoConstraints = NO;
    badge.backgroundColor = [HJRGB(10,34,58) colorWithAlphaComponent:0.85];
    badge.layer.cornerRadius = 11;
    badge.layer.borderWidth = 1;
    badge.layer.borderColor = [HJRGB(87,230,164) colorWithAlphaComponent:0.45].CGColor;
    UIView *dot = [[UIView alloc] init];
    dot.translatesAutoresizingMaskIntoConstraints = NO;
    dot.backgroundColor = HJRGB(87,230,164);
    dot.layer.cornerRadius = 3;
    UILabel *expire = [[UILabel alloc] init];
    expire.translatesAutoresizingMaskIntoConstraints = NO;
    expire.font = [UIFont boldSystemFontOfSize:11];
    expire.textColor = HJRGB(150,245,205);
    expire.textAlignment = NSTextAlignmentLeft;
    [badge addSubview:dot]; [badge addSubview:expire];
    [NSLayoutConstraint activateConstraints:@[
        [dot.leadingAnchor constraintEqualToAnchor:badge.leadingAnchor constant:9],
        [dot.centerYAnchor constraintEqualToAnchor:badge.centerYAnchor],
        [dot.widthAnchor constraintEqualToConstant:6],
        [dot.heightAnchor constraintEqualToConstant:6],
        [expire.leadingAnchor constraintEqualToAnchor:dot.trailingAnchor constant:6],
        [expire.trailingAnchor constraintEqualToAnchor:badge.trailingAnchor constant:-9],
        [expire.topAnchor constraintEqualToAnchor:badge.topAnchor constant:2],
        [expire.bottomAnchor constraintEqualToAnchor:badge.bottomAnchor constant:-2],
        [badge.heightAnchor constraintEqualToConstant:30],
    ]];
    badge.hidden = YES;
    self.expireBadge = badge;
    self.expireLabel = expire;

    UIButton *activate = [UIButton buttonWithType:UIButtonTypeSystem];
    activate.translatesAutoresizingMaskIntoConstraints = NO;
    [activate setTitle:@"激活" forState:UIControlStateNormal];
    [activate setTitleColor:HJThemeCyan() forState:UIControlStateNormal];
    activate.titleLabel.font = [UIFont boldSystemFontOfSize:15];
    activate.layer.cornerRadius = 12;
    activate.layer.borderWidth = 1;
    activate.layer.borderColor = [HJThemeCyan() colorWithAlphaComponent:0.5].CGColor;
    activate.backgroundColor = [HJRGB(18,42,72) colorWithAlphaComponent:0.62];
    [activate addTarget:self action:@selector(activateTapped) forControlEvents:UIControlEventTouchUpInside];

    UIStackView *right = [[UIStackView alloc] initWithArrangedSubviews:@[badge, activate]];
    right.translatesAutoresizingMaskIntoConstraints = NO;
    right.axis = UILayoutConstraintAxisHorizontal;
    right.alignment = UIStackViewAlignmentCenter;
    right.spacing = 10;
    [header addSubview:title]; [header addSubview:right];
    [NSLayoutConstraint activateConstraints:@[
        [header.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:8],
        [header.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:28],
        [header.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-28],
        [header.heightAnchor constraintEqualToConstant:48],
        [title.leadingAnchor constraintEqualToAnchor:header.leadingAnchor],
        [title.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        [title.heightAnchor constraintEqualToConstant:30],
        [title.widthAnchor constraintEqualToConstant:90],
        [right.trailingAnchor constraintEqualToAnchor:header.trailingAnchor],
        [right.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        [activate.widthAnchor constraintEqualToConstant:84],
        [activate.heightAnchor constraintEqualToConstant:42],
    ]];
    [[NSNotificationCenter defaultCenter] addObserver:self
        selector:@selector(licenseDidChange:) name:WQLicenseDidChangeNotification object:nil];
    [self updateExpireLabel];

    // 底部用户协议 + 版本
    UILabel *agreement = [[UILabel alloc] init];
    agreement.translatesAutoresizingMaskIntoConstraints = NO;
    agreement.text = @"用户协议";
    agreement.font = [UIFont systemFontOfSize:11];
    agreement.textColor = HJThemeInk3();
    agreement.textAlignment = NSTextAlignmentCenter;
    UILabel *version = [[UILabel alloc] init];
    version.translatesAutoresizingMaskIntoConstraints = NO;
    version.text = @"禾锦助手 · v1.2";
    version.font = [UIFont systemFontOfSize:10];
    version.textColor = [HJRGB(64,85,122) colorWithAlphaComponent:1.0];
    version.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:agreement]; [self.view addSubview:version];

    // 卡片区：单列通栏，一条一行，10 项均分铺满（与老版本排版一致）
    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.showsVerticalScrollIndicator = NO;
    [self.view addSubview:scroll];
    UIView *content = [[UIView alloc] init];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:content];

    UIStackView *rows = [[UIStackView alloc] init];
    rows.translatesAutoresizingMaskIntoConstraints = NO;
    rows.axis = UILayoutConstraintAxisVertical;
    rows.distribution = UIStackViewDistributionFillEqually;
    rows.spacing = 12;
    [content addSubview:rows];

    for (HJSettingItem *it in self.items) {
        [rows addArrangedSubview:[self makeCard:it]];
    }

    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:header.bottomAnchor constant:12],
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:22],
        [scroll.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-22],
        [scroll.bottomAnchor constraintEqualToAnchor:agreement.topAnchor constant:-12],

        // content 绑到 contentLayoutGuide，宽度绑 frameLayoutGuide；高度至少铺满可视区
        // （大屏均分铺满不滚动，小屏内容超出时自然撑高并滚动）。
        [content.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor],
        [content.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor],
        [content.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor],
        [content.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor],
        [content.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor],
        [content.heightAnchor constraintGreaterThanOrEqualToAnchor:scroll.frameLayoutGuide.heightAnchor],

        [rows.topAnchor constraintEqualToAnchor:content.topAnchor],
        [rows.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [rows.trailingAnchor constraintEqualToAnchor:content.trailingAnchor],
        [rows.bottomAnchor constraintEqualToAnchor:content.bottomAnchor],

        [agreement.bottomAnchor constraintEqualToAnchor:version.topAnchor constant:-8],
        [agreement.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [version.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-14],
        [version.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
    ]];
}

- (HJNewCardView *)makeCard:(HJSettingItem *)item
{
    HJNewCardView *card = [[HJNewCardView alloc] initWithTitle:item.name desc:item.desc
                            type:item.type c1:item.c1 c2:item.c2 hero:item.hero tag:item.tag];
    card.tag = [self.items indexOfObject:item];
    [card addTarget:self action:@selector(cardTapped:) forControlEvents:UIControlEventTouchUpInside];
    item.card = card;
    return card;
}

- (void)cardTapped:(HJNewCardView *)sender
{
    // 所有设置入口统一过授权门：未授权只弹激活窗，绝不放行任何修改。
    wq_license_gate(self, ^{
        HJSettingItem *item = self.items[sender.tag];
        [self.sheet removeFromSuperview];
        self.sheet = [[HJNewSheetView alloc] initWithItem:item delegate:self];
        [self.sheet showInView:self.view];
    });
}


- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    // 后台回来 / 退出后重开：只要未授权，就重新盖激活窗，防止绕过授权直接使用功能页。
    if (![WQLicense shared].authorized) wq_license_present_auth(self);
}

- (void)activateTapped
{
    wq_license_present_auth(self);
}


- (void)licenseDidChange:(NSNotification *)note
{
    (void)note;
    [self updateExpireLabel];
}

- (void)updateExpireLabel
{
    NSString *raw = [WQLicense shared].info.expireTime;
    if (raw.length > 16) raw = [raw substringToIndex:16]; // 保留到分钟：YYYY-MM-DD HH:mm
    if (raw.length) {
        self.expireLabel.text = [NSString stringWithFormat:@"到期 %@", raw];
        self.expireBadge.hidden = NO;
    } else {
        self.expireLabel.text = @"";
        self.expireBadge.hidden = YES;
    }
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - HJNewSheetDelegate

// 弹层停留期间授权可能失效：写值前再校验一次，防止绕过授权修改。
- (BOOL)licenseAllowedForSheetAction
{
    if ([WQLicense shared].authorized) return YES;
    [self.sheet removeFromSuperview];
    self.sheet = nil;
    wq_license_present_auth(self);
    return NO;
}

- (void)hjSheet:(HJNewSheetView *)sheet didSelectOption:(NSString *)option forItem:(HJSettingItem *)item
{
    (void)sheet;
    if (![self licenseAllowedForSheetAction]) return;
    item.value = option;
    item.card.valueLabel.text = option;

    NSString *itemId = item.itemId;
    if ([itemId isEqualToString:@"wide"]) {
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            NSString *err = nil;
            NSString *report = HJApplyWideAngle(YES, &err);
            dispatch_async(dispatch_get_main_queue(), ^{
                // 只有删除+补回+只读+回读校验全部通过才提示修改成功。
                [self toast:err ?: (report ? @"修改成功，重启游戏生效！" : @"修改失败，请重试。")];
            });
        });
        return;
    }

    // 经典画质帧率：写 UserQualitySetting。
    // 团队画质品质：写 UserQualitySettingTA。
    if ([itemId isEqualToString:@"quality"] || [itemId isEqualToString:@"team"]) {
        NSString *chosen = [option copy];
        BOOL isTeam = [itemId isEqualToString:@"team"];
        NSString *successText = isTeam ? @"修改成功，重启游戏生效！"
            : ([option isEqualToString:@"关闭"] ? @"关闭成功" : @"画质帧率修改成功，重启游戏生效！");
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            NSString *err = nil;
            if (isTeam) HJApplyTeamQuality(chosen, &err);
            else HJApplyQualityPreset(chosen, &err);
            dispatch_async(dispatch_get_main_queue(), ^{
                [self toast:err ?: successText];
            });
        });
        return;
    }

    // 风格：经典1 / 鲜艳2 / 写实3 / 柔和4 / 电影6。
    if ([itemId isEqualToString:@"style"]) {
        NSDictionary<NSString *, NSString *> *m = @{
            @"经典": @"1", @"鲜艳": @"2", @"写实": @"3", @"写真": @"3", @"柔和": @"4", @"电影": @"6"
        };
        NSString *val = m[option];
        if (!val) {
            [self toast:@"修改成功，重启游戏生效！"];
            return;
        }
        NSString *chosen = [val copy];
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            NSString *err = nil;
            HJApplyIniCVar(@"r.UserHDRSetting", chosen, &err);
            dispatch_async(dispatch_get_main_queue(), ^{
                [self toast:err ?: @"修改成功，重启游戏生效！"];
            });
        });
        return;
    }

    // 抗锯齿 / 阴影：开=1，关=0。
    if ([itemId isEqualToString:@"wand"] || [itemId isEqualToString:@"shadow"]) {
        NSString *key = [itemId isEqualToString:@"wand"] ? @"r.UserMSAASetting" : @"r.UserShadowSwitch";
        NSString *val = [option isEqualToString:@"开"] ? @"1" : @"0";
        NSString *chosen = [val copy];
        NSString *cvarKey = [key copy];
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            NSString *err = nil;
            HJApplyIniCVar(cvarKey, chosen, &err);
            dispatch_async(dispatch_get_main_queue(), ^{
                [self toast:err ?: @"修改成功，重启游戏生效！"];
            });
        });
        return;
    }

    [self toast:[NSString stringWithFormat:@"%@ 已设为 %@", item.name, option]];
}

- (void)hjSheet:(HJNewSheetView *)sheet didSetRange:(NSString *)value forItem:(HJSettingItem *)item
{
    (void)sheet;
    if (![self licenseAllowedForSheetAction]) return;
    item.value = value;
    item.card.valueLabel.text = HJRangeDisplay(item, value);

    // 超广角滑块：界面 0-10。无论档位，统一删除 Cached.sav 并从服务器补回预置存档。
    // 只有底层流程全部成功才提示修改成功。
    if ([item.itemId isEqualToString:@"wide"]) {
        NSInteger v = value.integerValue + 80;
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            NSString *err = nil;
            NSString *report = HJApplyWideAngleValue(v, &err);
            dispatch_async(dispatch_get_main_queue(), ^{
                [self toast:err ?: (report ? @"修改成功，重启游戏生效！" : @"修改失败，请重试。")];
            });
        });
    }

    // 分辨率：写入 UserCustom.ini 的 r.MobileContentScaleFactor，保留 6 位小数。
    if ([item.itemId isEqualToString:@"monitor"]) {
        NSString *cvar = [NSString stringWithFormat:@"%.6f", value.doubleValue];
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            NSString *err = nil;
            HJApplyIniCVar(@"r.MobileContentScaleFactor", cvar, &err);
            dispatch_async(dispatch_get_main_queue(), ^{
                [self toast:err ?: @"修改成功，重启游戏生效！"];
            });
        });
    }
}

- (void)hjSheet:(HJNewSheetView *)sheet didInput:(NSString *)value forItem:(HJSettingItem *)item
{
    (void)sheet;
    if (![self licenseAllowedForSheetAction]) return;
    item.value = value;
    item.card.valueLabel.text = value;

    // 亮度：数值 / 100 写入 ScreenLightness（200 -> 2.0）。
    // 冲刺：数值 / 100 写入 JoystickSprintParam（999 -> 9.99）。
    // 陀螺仪：数值 / 100 一次写入全部 17 个陀螺仪字段（800 -> 8.0）。
    NSString *itemId = item.itemId;
    NSInteger entered = [value integerValue];
    if ([itemId isEqualToString:@"sun"] || [itemId isEqualToString:@"speed"] || [itemId isEqualToString:@"target"]) {
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            NSString *err = nil;
            if ([itemId isEqualToString:@"sun"]) {
                HJApplyScreenLightness(entered, &err);
            } else if ([itemId isEqualToString:@"speed"]) {
                HJApplySprintSensitivity(entered, &err);
            } else {
                HJApplyGyroscopeSensitivity(entered, &err);
            }
            NSString *successText = [itemId isEqualToString:@"sun"]
                ? @"亮度修改成功，重启游戏生效！" : @"修改成功，重启游戏生效！";
            dispatch_async(dispatch_get_main_queue(), ^{
                [self toast:err ?: successText];
            });
        });
        return;
    }
    [self toast:[NSString stringWithFormat:@"%@ 已设为 %@", item.name, value]];
}

- (void)toast:(NSString *)message
{
    UILabel *t = [[UILabel alloc] init];
    t.text = message;
    t.font = [UIFont boldSystemFontOfSize:13];
    t.textColor = HJThemeInk();
    t.backgroundColor = [HJRGB(10,22,44) colorWithAlphaComponent:0.96];
    t.layer.cornerRadius = 12;
    t.layer.borderWidth = 1;
    t.layer.borderColor = [HJThemeCyan() colorWithAlphaComponent:0.5].CGColor;
    t.textAlignment = NSTextAlignmentCenter;
    t.numberOfLines = 0;
    t.lineBreakMode = NSLineBreakByWordWrapping;
    t.insetsLayoutMarginsFromSafeArea = NO;
    t.layoutMargins = UIEdgeInsetsMake(10, 14, 10, 14);
    t.alpha = 0;
    [self.view addSubview:t];
    t.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [t.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [t.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-60],
        [t.widthAnchor constraintLessThanOrEqualToAnchor:self.view.widthAnchor constant:-60],
        [t.heightAnchor constraintGreaterThanOrEqualToConstant:42],
    ]];
    [UIView animateWithDuration:0.2 animations:^{ t.alpha = 1; }
                     completion:^(BOOL f __unused){ [UIView animateWithDuration:0.2 delay:4.0 options:0 animations:^{ t.alpha = 0; }
                         completion:^(BOOL f2 __unused){ [t removeFromSuperview]; }]; }];
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    CAGradientLayer *glow = objc_getAssociatedObject(self, "glow");
    glow.frame = self.view.bounds;
}

@end
